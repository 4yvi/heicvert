import AppKit
import HEICConverterKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class AppModel {
    private(set) var list = PhotoList()
    private(set) var sizes = SizeBook()
    /// The photo open in the comparison.
    var opened: Photo.ID?
    var offer: DropOffer?
    private(set) var toast: Toast?
    private(set) var isStopping = false
    /// Started by Convert for the whole list: photos added meanwhile join it.
    @ObservationIgnored private var isBatch = false
    /// The queue has given its photos back and gets them again in a moment.
    @ObservationIgnored private var isRequeuing = false
    @ObservationIgnored private var isChangePending = false

    var preferences: Preferences {
        didSet {
            guard preferences != oldValue else { return }
            if demo == nil, let defaults { preferences.save(to: defaults) }
            settingsChanged(from: oldValue.conversion)
        }
    }

    struct Toast: Equatable {
        let id = UUID()
        let text: String
        var canUndo = false
    }

    /// Set when the window shows invented photos. Nothing is read, converted or remembered then.
    let demo: Demo?

    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let queue = ConversionQueue()
    @ObservationIgnored private var queueTask: Task<Void, Never>?
    @ObservationIgnored private var requeueTask: Task<Void, Never>?
    @ObservationIgnored private var estimateTask: Task<Void, Never>?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private let thumbnails = Thumbnails()
    /// Apart from each other, so that the comparison does not wait for an estimate.
    @ObservationIgnored private let previewWorker = EncodingWorker()
    @ObservationIgnored private let sizeWorker = EncodingWorker()

    /// Without `defaults` the settings are not remembered.
    init(demo: Demo? = nil, defaults: UserDefaults? = .standard) {
        self.demo = demo
        self.defaults = defaults
        if let demo {
            (preferences, list, sizes) = (demo.preferences, PhotoList(demo.photos), demo.sizes)
            opened = demo.opensFirst ? demo.photos.first?.id : nil
            offer = demo.offer
            sizes.update(list, preferences.conversion)
            return
        }
        preferences = defaults.map(Preferences.init(from:)) ?? Preferences()
        Task { [weak self, updates = queue.updates] in
            for await item in updates { self?.follow(item) }
        }
    }

    private var settings: ConversionSettings { preferences.conversion }

    // MARK: What the window says

    var photos: [Photo] { list.photos }
    var isRunning: Bool { list.isRunning }
    var openedPhoto: Photo? { opened.flatMap { list[$0] } }

    private func count(_ matches: (Photo) -> Bool) -> Int { list.photos.count(where: matches) }

    private var pendingCount: Int { count { list.needsConversion($0, settings) } }
    var canConvert: Bool { !isRunning && pendingCount > 0 }

    var convertTitle: String {
        guard !photos.isEmpty else { return "Convert" }
        let pending = pendingCount
        if pending == 0 {
            if count({ $0.state == .exists }) > 0 { return "Waiting for your answer" }
            return count(\.hasFailed) > 0 ? "Nothing left to convert" : "All done"
        }
        if count(\.hasUnsavedResult) == pending { return "Try again" }
        return count { list.isStale($0, settings) } == pending ? "Convert again as \(settings.format.title)"
                                                               : "Convert \(countText(pending))"
    }

    var title: String {
        if photos.isEmpty { return "Photos" }
        let ahead = count { $0.state == .waiting || $0.state == .queued }
        if isRunning { return "Converting \(max(1, photos.count - ahead)) of \(photos.count)" }
        let done = count { $0.state == .done }
        return done > 0 && ahead == 0 ? "\(countText(done)) converted" : countText(photos.count)
    }

    /// What needs the user, if anything does.
    var trouble: String? {
        let questions = count { $0.state == .exists }
        let unreadable = count { if case .failed(.notAnImage) = $0.state { true } else { false } }
        let unsaved = count(\.hasUnsavedResult)
        let others = count(\.hasFailed) - unreadable - unsaved
        let parts = [questions > 0 ? "\(questions) \(questions == 1 ? "needs" : "need") your answer" : nil,
                     unreadable > 0 ? "\(unreadable) could not be read" : nil,
                     unsaved > 0 ? "\(unsaved) could not be saved" : nil,
                     others > 0 ? "\(others) could not be converted" : nil].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    var subtitle: String {
        if photos.isEmpty { return "Nothing here yet" }
        if isRunning { return isStopping ? "Finishing the current photo" : "You can keep adding photos" }
        guard count({ $0.state == .done }) > 0, count({ $0.state == .waiting }) == 0
        else { return "Check the settings and press Convert" }
        let places = Set(photos.filter { $0.state == .done }.map { $0.result?.settings.outputDir })
        guard places.count == 1, let place = places.first else { return "Saved" }
        return place.map { "Saved to \($0.lastPathComponent)" } ?? "Saved next to the originals"
    }

    /// `2.4 MB → about 2.6 MB`
    func sizeLine(for photo: Photo) -> String {
        let before = sizeText(photo.bytes)
        if photo.hasFailed, !photo.hasUnsavedResult { return before }
        if photo.state == .done, let result = photo.result { return "\(before) → \(sizeText(result.bytes))" }
        return "\(before) → " + (sizes.estimate(for: photo).map { "about \(sizeText($0))" } ?? "…")
    }

    /// The size this very photo gets with the current settings.
    func sizeAfter(_ photo: Photo) -> String? {
        if let exact = sizes[photo.url, Encoding(settings)] { return sizeText(exact) }
        return sizes.estimate(for: photo).map { "about \(sizeText($0))" }
    }

    // MARK: Adding

    func add(_ urls: [URL]) {
        guard demo == nil, !urls.isEmpty else { return }
        Task {
            let found = await Intake.find(urls, for: settings.format)
            let new = list.add(found.files)
            let added = new.count
            if added > 0 { opened = nil }
            let skipped = found.skipped > 0 ? "\(countText(found.skipped, "other file")) skipped" : nil
            if added == 0 {
                say([found.files.isEmpty ? "No HEIC photos found" : "Already in the list", skipped]
                    .compactMap(\.self).joined(separator: ", "))
            } else if let skipped {
                say("\(countText(added)) added, \(skipped)")
            }
            guard added > 0 else { return }
            let urls = new.map(\.url)
            onQueue { await $0.queue.protect(urls) }
            if isBatch, isRunning {
                list.queueWaiting(among: Set(new.map(\.id)))
                submit()
            }
            changed()
        }
    }

    func choosePhotos() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [.heic, .heif]
        panel.prompt = "Add"
        panel.message = "Choose HEIC photos or folders"
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Converted photos will be saved to this folder"
        if case .folder(let url) = preferences.destination { panel.directoryURL = url }
        if panel.runModal() == .OK, let url = panel.url { preferences.destination = .folder(url) }
    }

    // MARK: The list. None of this touches files.

    func remove(_ photo: Photo) {
        guard photo.state != .running else { return }
        if opened == photo.id { opened = nil }
        list.remove(photo.id)
        if photo.state == .queued { requeue() }
        say("\(photo.name) removed from the list", canUndo: true)
        changed()
    }

    func clear() {
        guard !photos.isEmpty else { return }
        opened = nil
        if isRunning { stop() }
        list.clear()
        say("List cleared. Files are not touched", canUndo: true)
        changed()
    }

    var canUndo: Bool { toast?.canUndo == true }

    func undo() {
        guard canUndo else { return }
        let returned = list.undo()
        toast = nil
        if isBatch, isRunning {
            list.queueWaiting(among: Set(returned.map(\.id)))
            submit()
        }
        changed()
    }

    private func say(_ text: String, canUndo: Bool = false) {
        if !canUndo { list.forgetRemoved() }
        let toast = Toast(text: text, canUndo: canUndo)
        self.toast = toast
        AccessibilityNotification.Announcement(text).post()
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(canUndo ? 8 : 5))
            guard !Task.isCancelled else { return }
            self.toast = nil
            list.forgetRemoved()
        }
    }

    func show(_ photo: Photo) {
        guard demo == nil, let output = photo.result?.output else { return }
        if FileManager.default.fileExists(atPath: output.path) {
            NSWorkspace.shared.activateFileViewerSelecting([output])
        } else {
            say("\(output.lastPathComponent) is no longer there")
        }
    }

    func step(by offset: Int) {
        let comparable = photos.filter { !$0.hasFailed }
        guard let index = comparable.firstIndex(where: { $0.id == opened }) else { return }
        opened = comparable[(index + offset + comparable.count) % comparable.count].id
    }

    // MARK: Converting

    func convert() {
        guard demo == nil else { return }
        opened = nil
        list.queueAll(settings)
        isBatch = true
        submit()
        changed()
    }

    /// Converts one photo: after an answer, or once more after a failure.
    func convert(_ photo: Photo, answer: ExistingFilePolicy? = nil) {
        guard demo == nil else { return }
        list.queue(photo.id, answer: answer)
        submit()
        changed()
    }

    func stop() {
        guard demo == nil else { return }
        isStopping = true
        isBatch = false
        requeueTask?.cancel()
        onQueue { model in await model.queue.cancel() }
    }

    /// Everything the queue is told goes one after another.
    private func onQueue(_ work: @escaping @MainActor (AppModel) async -> Void) {
        queueTask = Task { [queueTask] in
            await queueTask?.value
            await work(self)
        }
    }

    private func submit() {
        isStopping = false
        onQueue { await $0.handOver() }
    }

    private func handOver() async {
        let batch = Dictionary(grouping: list.takeUnsubmitted()) { $0.answer ?? settings.existing }
        let current = settings
        // Once more, because files and links may have changed since the photos were added.
        await queue.protect(photos.map(\.url))
        for (policy, photos) in batch {
            var settings = current
            settings.existing = policy
            let accepted = Set(await queue.add(photos.map(\.url), settings: settings).map(\.input))
            let missed = photos.filter { !accepted.contains($0.url) }
            guard !missed.isEmpty else { continue }
            // Either the file is gone, or the queue is still busy with it since before the list was cleared.
            let items = await queue.items.filter { !$0.isSettled }
            let unfinished = Dictionary(items.map { ($0.input, $0) }) { $1 }
            for photo in missed {
                if let item = unfinished[photo.url] {
                    list.adopt(item)
                } else {
                    list.fail(photo.url, .fileNotFound(photo.url.path))
                }
            }
        }
        changed()
    }

    /// Hands the photos that have not started over again: with new settings or without a removed one.
    private func requeue() {
        onQueue { model in
            let urls = model.photos.filter { $0.state == .queued }.map(\.url)
            model.isRequeuing = true
            defer {
                model.isRequeuing = false
                model.changed()
            }
            await model.queue.cancel()
            // A photo that has just started is finished as it is.
            let latest = Dictionary(await model.queue.items.map { ($0.input, $0.state) }) { $1 }
            guard !model.isStopping else { return }
            model.list.returnToQueue(urls.filter { latest[$0] == .cancelled })
            await model.handOver()
        }
    }

    private func follow(_ item: ConversionItem) {
        list.apply(item)
        // Thousands of updates can come at once, and a change costs a walk over the whole list.
        guard !isChangePending else { return }
        isChangePending = true
        Task {
            try? await Task.sleep(for: .milliseconds(100))
            isChangePending = false
            changed()
        }
    }

    private func settingsChanged(from old: ConversionSettings) {
        guard settings != old else { return }
        list.settingsChanged(from: old, to: settings)
        if isRunning, !isStopping, demo == nil {
            requeueTask?.cancel()
            requeueTask = Task {
                try? await Task.sleep(for: .milliseconds(400))
                if !Task.isCancelled, isRunning, !isStopping { requeue() }
            }
        }
        changed()
    }

    // MARK: Sizes and pictures

    /// Follows any change of the list or of the settings.
    private func changed() {
        if !list.isBusy, !isRequeuing { (isStopping, isBatch) = (false, false) }
        if opened != nil, openedPhoto?.hasFailed != false { opened = nil }
        sizes.update(list, settings)
        estimateTask?.cancel()
        // While photos are converted, their own results feed the estimate.
        guard demo == nil, !isRunning, !photos.isEmpty else { return }
        estimateTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            var tried = Set<URL>()
            let settings = settings
            while !Task.isCancelled, tried.count < 6,
                  let photo = sizes.nextSample(in: list, settings, skipping: tried) {
                tried.insert(photo.url)
                await measure(photo, settings)
            }
        }
    }

    /// Encodes the whole photo, which is the only way to know its size.
    private func measure(_ photo: Photo, _ settings: ConversionSettings) async {
        guard sizes[photo.url, Encoding(settings)] == nil,
              let size = await sizeWorker.size(of: photo.url, settings) else { return }
        sizes[photo.url, Encoding(settings)] = size
        sizes.update(list, self.settings)
    }

    func measureOpened(_ photo: Photo) async {
        if demo == nil { await measure(photo, settings) }
    }

    func cachedThumbnail(_ photo: Photo, side: Int) -> CGImage? {
        demo?.picture(of: photo) ?? thumbnails.cached(photo.url, side: side)
    }

    func thumbnail(_ photo: Photo, side: Int) async -> CGImage? {
        if let demo { return demo.picture(of: photo) }
        return await thumbnails.load(photo.url, side: side)
    }

    func result(_ photo: Photo, side: Int) async -> CGImage? {
        if let demo { return demo.result(of: photo, settings) }
        return await previewWorker.preview(of: photo.url, settings, maxPixelSize: side)
    }
}
