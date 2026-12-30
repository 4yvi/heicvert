import Foundation
import HEICConverterKit

/// Sizes of real results, and what they say about the photos that have not been encoded yet.
struct SizeBook {
    private var known: [URL: [Encoding: Int]] = [:]
    /// Size of a result relative to its original, for the current settings. `nil` until something has been encoded.
    private(set) var ratio: Double?
    private(set) var totals = Totals()

    struct Totals: Equatable {
        var before = 0
        /// `nil` until there is something to judge by.
        var after: Int?
        /// Every photo has been converted with these settings.
        var isExact = false
    }

    subscript(url: URL, encoding: Encoding) -> Int? {
        get { known[url]?[encoding] }
        set { known[url, default: [:]][encoding] = newValue }
    }

    func estimate(for photo: Photo) -> Int? { ratio.map { Int(Double(photo.bytes) * $0) } }

    /// Unreadable photos take no part: they will have no result.
    mutating func update(_ list: PhotoList, _ settings: ConversionSettings) {
        let encoding = Encoding(settings)
        for photo in list.photos {
            if let result = photo.result { known[photo.url, default: [:]][Encoding(result.settings)] = result.bytes }
        }
        let photos = list.photos.filter { !$0.hasFailed || $0.hasUnsavedResult }
        let samples = photos.compactMap { photo in known[photo.url]?[encoding].map { (photo.bytes, $0) } }
        let input = samples.reduce(0) { $0 + $1.0 }
        ratio = input > 0 ? Double(samples.reduce(0) { $0 + $1.1 }) / Double(input) : nil

        totals.before = photos.reduce(0) { $0 + $1.bytes }
        totals.after = ratio.map { ratio in
            photos.reduce(0) { $0 + (known[$1.url]?[encoding] ?? Int(Double($1.bytes) * ratio)) }
        }
        totals.isExact = photos.allSatisfy { $0.state == .done && !list.isStale($0, settings) }
    }

    /// The next photo worth encoding for the estimate: up to three, spread over the list.
    func nextSample(in list: PhotoList, _ settings: ConversionSettings, skipping: Set<URL>) -> Photo? {
        let encoding = Encoding(settings)
        let photos = list.photos.filter { (!$0.hasFailed || $0.hasUnsavedResult) && !skipping.contains($0.url) }
        guard photos.count(where: { known[$0.url]?[encoding] != nil }) < min(3, photos.count) else { return nil }
        return [0, photos.count / 2, photos.count - 1].map { photos[$0] }.first { known[$0.url]?[encoding] == nil }
            ?? photos.first { known[$0.url]?[encoding] == nil }
    }
}

/// `2.4 MB`, the way Finder counts.
func sizeText(_ bytes: Int) -> String {
    let units = [(1e9, "GB"), (1e6, "MB")]
    for (unit, name) in units where Double(bytes) >= unit * 0.1 {
        let value = Double(bytes) / unit
        if unit == 1e9, value < 1 { continue }
        return (value >= 100 ? String(Int(value.rounded())) : String(format: "%.1f", value)) + " " + name
    }
    return "\(bytes > 0 ? max(1, bytes / 1000) : 0) KB"
}

func countText(_ count: Int, _ noun: String = "photo") -> String { "\(count) \(noun)\(count == 1 ? "" : "s")" }
