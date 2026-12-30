import Foundation
import HEICConverterKit

struct Photo: Identifiable, Equatable {
    enum State: Equatable {
        /// In the list, not to be converted until asked.
        case waiting
        /// Its turn will come.
        case queued
        case running
        case done
        /// The name is taken; the user has to decide.
        case exists
        case failed(ConverterError)
    }

    struct Result: Equatable {
        let output: URL
        let bytes: Int
        let settings: ConversionSettings
    }

    let id = UUID()
    let url: URL
    /// Changes when the conversion reports the size it has read.
    var bytes: Int
    var state = State.waiting
    /// The last result, kept while the photo is converted again.
    var result: Result?
    /// "Replace" or "Keep both" for this photo alone.
    var answer: ExistingFilePolicy?
    /// The item of the queue that speaks for this photo, and whether the queue has the photo at all.
    var job: ConversionItem.ID?
    var isSubmitted = false

    var name: String { url.lastPathComponent }
    var isInProgress: Bool { state == .queued || state == .running }
    var hasFailed: Bool { if case .failed = state { true } else { false } }
    /// The photo itself is fine, only the result could not be saved.
    var hasUnsavedResult: Bool {
        switch state {
        case .failed(.writeFailed), .failed(.outputExists), .failed(.outputIsSource): true
        default: false
        }
    }
}

/// The photos in the window and what is to happen to each. Knows nothing about views or about the queue at work.
struct PhotoList {
    private(set) var photos: [Photo]
    /// What `undo` brings back, with the places it was taken from.
    private(set) var removed: [(index: Int, photo: Photo)] = []
    /// Places of the photos by file.
    private var indexes: [URL: Int] = [:]

    init(_ photos: [Photo] = []) {
        self.photos = photos
        updateIndexes()
    }

    private mutating func updateIndexes() {
        indexes = Dictionary(photos.enumerated().map { ($1.url, $0) }) { first, _ in first }
    }

    subscript(id: Photo.ID) -> Photo? { photos.first { $0.id == id } }

    var isRunning: Bool { photos.contains(where: \.isInProgress) }
    /// Also true while the queue finishes a photo that has just been taken off the list.
    var isBusy: Bool { isRunning || removed.contains { $0.photo.isInProgress } }

    /// Converted, but not with these settings.
    func isStale(_ photo: Photo, _ settings: ConversionSettings) -> Bool {
        guard photo.state == .done, let result = photo.result else { return false }
        return !result.settings.givesSameResult(as: settings)
    }

    func needsConversion(_ photo: Photo, _ settings: ConversionSettings) -> Bool {
        photo.state == .waiting || photo.hasUnsavedResult || isStale(photo, settings)
    }

    // MARK: Editing

    /// Adds the files that are not in the list yet and returns their photos.
    mutating func add(_ files: [(url: URL, bytes: Int)]) -> [Photo] {
        var known = Set(photos.map(\.url))
        let new = files.filter { known.insert($0.url).inserted }.map { Photo(url: $0.url, bytes: $0.bytes) }
        photos += new
        updateIndexes()
        return new
    }

    mutating func remove(_ id: Photo.ID) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        removed = [(index, photos.remove(at: index))]
        updateIndexes()
    }

    mutating func clear() {
        removed = photos.enumerated().map { ($0.offset, $0.element) }
        photos = []
        updateIndexes()
    }

    /// Photos come back as they are now: a conversion that was going on may have finished meanwhile.
    /// Returns those that came back.
    @discardableResult
    mutating func undo() -> [Photo] {
        let returned = removed.filter { indexes[$0.photo.url] == nil }
        for (index, photo) in returned { photos.insert(photo, at: min(index, photos.count)) }
        removed = []
        updateIndexes()
        return returned.map(\.photo)
    }

    mutating func forgetRemoved() { removed = [] }

    // MARK: Converting

    /// Everything that has no result with these settings.
    mutating func queueAll(_ settings: ConversionSettings) {
        for index in photos.indices where needsConversion(photos[index], settings) { queue(index) }
    }

    /// Those of the photos that wait join a conversion that is going on.
    mutating func queueWaiting(among ids: Set<Photo.ID>) {
        for index in photos.indices where photos[index].state == .waiting && ids.contains(photos[index].id) { queue(index) }
    }

    /// `answer` is for a photo in the `exists` state; without one this is another try.
    mutating func queue(_ id: Photo.ID, answer: ExistingFilePolicy? = nil) {
        guard let index = photos.firstIndex(where: { $0.id == id }), !photos[index].isInProgress else { return }
        if let answer { photos[index].answer = answer }
        queue(index)
    }

    private mutating func queue(_ index: Int) {
        photos[index].state = .queued
        photos[index].isSubmitted = false
    }

    /// The question "replace or keep both" is about one place and one format; after a change it is not valid.
    /// Nor is a failure to save there.
    mutating func settingsChanged(from old: ConversionSettings, to new: ConversionSettings) {
        let isNewPlace = old.format != new.format || old.outputDir != new.outputDir
        guard isNewPlace || old.existing != new.existing else { return }
        for index in photos.indices {
            if isNewPlace {
                photos[index].answer = nil
                if photos[index].hasUnsavedResult { photos[index].state = .waiting }
            }
            if photos[index].state == .exists { photos[index].state = .waiting }
        }
    }

    /// Queued photos the queue does not have yet, marked as handed over.
    mutating func takeUnsubmitted() -> [Photo] {
        photos.indices.filter { photos[$0].state == .queued && !photos[$0].isSubmitted }.map {
            photos[$0].isSubmitted = true
            return photos[$0]
        }
    }

    /// Takes photos back from a cancelled queue, to be handed over again.
    mutating func returnToQueue(_ urls: [URL]) {
        for url in urls {
            if let index = indexes[url], photos[index].state != .running { queue(index) }
        }
    }

    /// Follows the queue. Updates come in order, and a newer item for the same file always starts with `waiting`.
    mutating func apply(_ item: ConversionItem) {
        if let index = indexes[item.input] {
            Self.apply(item, to: &photos[index])
        } else if let index = removed.firstIndex(where: { $0.photo.url == item.input }) {
            Self.apply(item, to: &removed[index].photo)
        }
    }

    /// Makes `item` speak for its photo, for when the first update was missed.
    mutating func adopt(_ item: ConversionItem) {
        guard let index = indexes[item.input] else { return }
        photos[index].job = item.id
        Self.apply(item, to: &photos[index])
    }

    mutating func fail(_ url: URL, _ error: ConverterError) {
        if let index = indexes[url] { photos[index].state = .failed(error) }
    }

    private static func apply(_ item: ConversionItem, to photo: inout Photo) {
        if item.state == .waiting {
            photo.job = item.id
            photo.isSubmitted = true
            photo.state = .queued
            return
        }
        guard photo.job == item.id else { return }
        switch item.state {
        case .waiting: break
        case .running: photo.state = .running
        case .done(let output, let inputBytes, let outputBytes):
            photo.state = .done
            photo.answer = nil
            if inputBytes > 0 { photo.bytes = inputBytes }
            photo.result = .init(output: output, bytes: outputBytes, settings: item.settings)
        case .exists: photo.state = .exists
        case .failed(let error): photo.state = .failed(error)
        case .cancelled:
            photo.state = .waiting
            photo.isSubmitted = false
        }
    }
}
