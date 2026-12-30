import Foundation

/// Picks result names so that no original and no other result of the batch is ever hit.
struct OutputNamer: Sendable {
    static let compressedSuffix = "-compressed"

    private var inputFiles = Set<FileIdentity>()
    private var inputPaths = Set<PathKey>()
    private var claims: [PathKey: PathKey] = [:]
    /// Files that a result may replace: earlier results and those the user was asked about.
    /// Only where they were then: one that has been moved elsewhere belongs to the user.
    private var replaceable: [PathKey: FileIdentity] = [:]
    /// Results as they were when written, and the last one for each place.
    private var written: [PathKey: FileStamp] = [:]
    private var results: [Place: URL] = [:]
    private var questions: [Place: URL] = [:]

    /// One photo converted to one format in one folder.
    struct Place: Hashable {
        let input: PathKey
        let directory: String
        let format: OutputFormat

        init(_ input: URL, _ settings: ConversionSettings) {
            self.input = PathKey(input, ignoringCase: false)
            directory = (settings.outputDir ?? input.deletingLastPathComponent()).standardizedFileURL.path
            format = settings.format
        }
    }

    mutating func addInput(_ url: URL) {
        if let id = FileIdentity(url) { inputFiles.insert(id) }
        inputPaths.insert(PathKey(url))
    }

    /// Reserves `output` for `input`. The output folder must already exist.
    mutating func claim(_ output: URL, for input: URL) {
        claims[PathKey(output)] = PathKey(input, ignoringCase: false)
    }

    /// Marks a finished result as ours, so that a later one may replace it.
    mutating func recordWritten(_ output: URL, for place: Place) {
        replaceable[PathKey(output)] = FileIdentity(output)
        written[PathKey(output)] = FileStamp(output)
        results[place] = output
        questions[place] = nil
    }

    /// The user is being asked about `output`; an answer is good for this file only.
    mutating func recordQuestion(_ output: URL, for place: Place) {
        replaceable[PathKey(output)] = FileIdentity(output)
        questions[place] = output
    }

    /// True for a result of this batch that nobody has changed since.
    func isUntouchedResult(_ url: URL) -> Bool {
        guard let stamp = written[PathKey(url)] else { return false }
        return stamp == FileStamp(url)
    }

    /// Where a result goes under `policy`. It may still exist unless the policy is to keep both.
    func output(for input: URL, _ settings: ConversionSettings, policy: ExistingFilePolicy) -> URL {
        func next(avoidingExisting: Bool = false) -> URL {
            output(for: input, directory: settings.outputDir, format: settings.format,
                   avoidingExisting: avoidingExisting, asking: policy == .ask)
        }
        let place = Place(input, settings)
        switch policy {
        case .ask:
            if let last = results[place], isUntouchedResult(last), !isInput(last) { return last }
            return next()
        case .replace:
            let output = next()
            // The file in question has become a photo of the batch. Nobody agreed to lose another one instead.
            if let asked = questions[place], PathKey(asked) != PathKey(output) { return next(avoidingExisting: true) }
            return output
        case .keepBoth:
            return next(avoidingExisting: true)
        }
    }

    /// The result may still exist on disk unless `avoidingExisting` is set.
    /// With `asking`, a result changed by someone else keeps its name: the user will be asked about it.
    func output(for input: URL, directory: URL?, format: OutputFormat, avoidingExisting: Bool = false,
                asking: Bool = false) -> URL {
        let directory = directory ?? input.deletingLastPathComponent()
        let owner = PathKey(input, ignoringCase: false)
        func url(_ name: String) -> URL {
            directory.appendingPathComponent(name).appendingPathExtension(format.fileExtension)
        }

        func isOriginal(_ url: URL) -> Bool {
            if isInput(url) { return true }
            guard Self.isForeignOriginal(url) else { return false }
            if asking, written[PathKey(url)] != nil { return false }
            return FileIdentity(url).map { replaceable[PathKey(url)] != $0 } ?? true
        }

        var base = input.deletingPathExtension().lastPathComponent
        if isOriginal(url(base)) { base += Self.compressedSuffix }
        var candidate = url(base)
        var number = 2
        while isOriginal(candidate) || (claims[PathKey(candidate)] ?? owner) != owner
                || (avoidingExisting && entryExists(candidate)) {
            candidate = url("\(base) \(number)")
            number += 1
        }
        return candidate
    }

    /// An existing HEIC file that is not known to be a result may be someone's only copy of a photo.
    static func isForeignOriginal(_ url: URL) -> Bool {
        FileScanner.isHEIC(url) && !FileScanner.isCompressedResult(url) && entryExists(url)
    }

    private func isInput(_ url: URL) -> Bool {
        if inputPaths.contains(PathKey(url)) { return true }
        return FileIdentity(url).map(inputFiles.contains) ?? false
    }
}
