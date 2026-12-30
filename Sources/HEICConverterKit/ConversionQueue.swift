import Foundation

/// What to do when the result file is already there.
public enum ExistingFilePolicy: String, CaseIterable, Sendable {
    /// Leave the file in the `exists` state until `resolve` is called.
    /// A result of the same queue that nobody has changed since is replaced without asking.
    case ask
    case replace
    /// Save under a numbered name: `photo 2.png`.
    case keepBoth
}

public struct ConversionSettings: Equatable, Sendable {
    public var format: OutputFormat
    public var quality: Double
    public var keepLocation: Bool
    /// `nil` puts results next to the originals.
    public var outputDir: URL?
    public var existing: ExistingFilePolicy

    public init(format: OutputFormat = .png, quality: Double = Converter.defaultQuality, keepLocation: Bool = true,
                outputDir: URL? = nil, existing: ExistingFilePolicy = .ask) {
        self.format = format
        self.quality = quality
        self.keepLocation = keepLocation
        self.outputDir = outputDir
        self.existing = existing
    }
}

public struct ConversionItem: Identifiable, Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case waiting
        case running
        case done(output: URL, inputBytes: Int, outputBytes: Int)
        case exists(URL)
        case failed(ConverterError)
        case cancelled
    }

    public let id = UUID()
    public let input: URL
    public let settings: ConversionSettings
    public internal(set) var state: State = .waiting

    /// False while the queue still has work to do on this file.
    public var isSettled: Bool { state != .waiting && state != .running }
}

/// Converts files one at a time in the background.
///
/// One queue is one batch: its results never overwrite each other, any file added to it,
/// or an existing HEIC photo it did not write itself.
/// Items of a file are forgotten when it is added again, cancelled ones with the next addition of any file.
public actor ConversionQueue {
    /// Every state change, in order. Meant for a single reader.
    public nonisolated let updates: AsyncStream<ConversionItem>
    public private(set) var items: [ConversionItem] = []

    private let continuation: AsyncStream<ConversionItem>.Continuation
    private var positions: [UUID: Int] = [:]
    private var pending: [UUID] = []
    private var answers: [UUID: ExistingFilePolicy] = [:]
    private var namer = OutputNamer()
    private var isWorking = false

    public init() {
        (updates, continuation) = AsyncStream.makeStream()
    }

    deinit { continuation.finish() }

    /// Names photos that results must never replace although they are not to be converted now.
    /// Symlinks and hard links to them are protected too.
    public func protect(_ urls: [URL]) {
        for url in urls { namer.addInput(url) }
    }

    /// Adds files and folders; can be called while the queue is working.
    /// Skips anything that is not HEIC and files already waiting with the same settings.
    @discardableResult
    public func add(_ urls: [URL], settings: ConversionSettings = .init(), recursive: Bool = true) -> [ConversionItem] {
        let unfinished = Set(items.filter { !$0.isSettled && $0.settings == settings }.map { PathKey($0.input) })
        let added = FileScanner.scan(urls, recursive: recursive, skippingCompressed: settings.format == .heic,
                                     outputDir: settings.outputDir)
            .filter { !unfinished.contains(PathKey($0)) }
            .map { ConversionItem(input: $0, settings: settings) }
        forgetItems(replacedBy: added)
        for item in added {
            namer.addInput(item.input)
            positions[item.id] = items.count
            items.append(item)
            pending.append(item.id)
            continuation.yield(item)
        }
        startIfNeeded()
        return added
    }

    /// Answers for a file in the `exists` state; other files are left alone.
    public func resolve(_ id: ConversionItem.ID, with policy: ExistingFilePolicy) {
        guard let position = positions[id], case .exists = items[position].state else { return }
        answers[id] = policy
        pending.append(id)
        update(id, .waiting)
        startIfNeeded()
    }

    public func resolveAll(with policy: ExistingFilePolicy) {
        for item in items { resolve(item.id, with: policy) }
    }

    /// Drops the files that have not started. The current one is finished normally.
    public func cancel() {
        let dropped = pending
        pending = []
        for id in dropped { update(id, .cancelled) }
    }

    private func forgetItems(replacedBy added: [ConversionItem]) {
        guard !added.isEmpty else { return }
        let inputs = Set(added.map(\.input))
        items.removeAll { $0.state == .cancelled || ($0.isSettled && inputs.contains($0.input)) }
        positions = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0) })
        answers = answers.filter { positions[$0.key] != nil }
    }

    private func startIfNeeded() {
        guard !isWorking, !pending.isEmpty else { return }
        isWorking = true
        Task { await work() }
    }

    private func work() async {
        while !pending.isEmpty {
            let id = pending.removeFirst()
            guard let position = positions[id] else { continue }
            update(id, await process(items[position]))
        }
        isWorking = false
    }

    private func process(_ item: ConversionItem) async -> ConversionItem.State {
        let settings = item.settings
        let policy = answers[item.id] ?? settings.existing
        let place = OutputNamer.Place(item.input, settings)
        func nextOutput() -> URL { namer.output(for: item.input, settings, policy: policy) }
        func ask(_ output: URL) -> ConversionItem.State {
            namer.recordQuestion(output, for: place)
            return .exists(output)
        }

        if policy == .ask {   // no need to encode only to find the name taken
            let output = nextOutput()
            if entryExists(output), !namer.isUntouchedResult(output) {
                namer.claim(output, for: item.input)
                return ask(output)
            }
        }
        update(item.id, .running)
        do {
            let data = try await Self.encode(item)
            // The name is chosen again: files may have been added or created meanwhile.
            // From here to the rename nothing suspends, so `add` and `protect` cannot interfere.
            try FileWriter.createDirectory(for: nextOutput())
            var output = nextOutput()
            while true {
                namer.claim(output, for: item.input)
                let mayReplace = policy == .replace ? entryExists(output)
                    : policy == .ask && namer.isUntouchedResult(output)
                do {
                    try FileWriter.write(data, to: output, replacing: mayReplace)
                    break
                } catch ConverterError.outputExists(_) {   // taken by another program just now
                    if policy == .ask { return ask(output) }
                    output = nextOutput()
                }
            }
            namer.recordWritten(output, for: place)
            let inputBytes = try? FileManager.default.attributesOfItem(
                atPath: item.input.resolvingSymlinksInPath().path)[.size] as? Int
            return .done(output: output, inputBytes: inputBytes ?? 0, outputBytes: data.count)
        } catch {
            return .failed(error as? ConverterError ?? .writeFailed(item.input.path))
        }
    }

    @concurrent
    private static func encode(_ item: ConversionItem) async throws -> Data {
        try Converter.encode(input: item.input, format: item.settings.format, quality: item.settings.quality,
                             keepLocation: item.settings.keepLocation)
    }

    private func update(_ id: UUID, _ state: ConversionItem.State) {
        guard let position = positions[id] else { return }
        items[position].state = state
        continuation.yield(items[position])
    }
}
