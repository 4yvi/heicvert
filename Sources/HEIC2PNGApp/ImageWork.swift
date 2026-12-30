import CoreGraphics
import Foundation
import HEICConverterKit
import ImageIO

/// Encodes one photo at a time, away from the main thread. Work that is cancelled while it waits is skipped.
actor EncodingWorker {
    func size(of url: URL, _ settings: ConversionSettings) -> Int? {
        if Task.isCancelled { return nil }
        return try? Converter.encode(input: url, format: settings.format, quality: settings.quality,
                                     keepLocation: settings.keepLocation).count
    }

    /// What the result will look like, in a reduced size.
    func preview(of url: URL, _ settings: ConversionSettings, maxPixelSize: Int) -> CGImage? {
        if Task.isCancelled { return nil }
        guard let data = try? Converter.encode(input: url, format: settings.format, quality: settings.quality,
                                               maxPixelSize: maxPixelSize) else { return nil }
        return decodeImage(data)
    }
}

func decodeImage(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
}

/// Previews of the originals: a few are read at a time, and the memory they take is limited.
@MainActor
final class Thumbnails {
    private let cache = NSCache<NSString, CGImage>()
    private let gate = Gate(limit: 3)

    init() { cache.totalCostLimit = 160 << 20 }

    private func key(_ url: URL, _ side: Int) -> NSString { "\(side) \(url.path)" as NSString }

    func cached(_ url: URL, side: Int) -> CGImage? { cache.object(forKey: key(url, side)) }

    func load(_ url: URL, side: Int) async -> CGImage? {
        if let image = cached(url, side: side) { return image }
        await gate.enter()
        // The card may have scrolled away while waiting.
        let image = Task.isCancelled ? nil : await Self.read(url, side: side)
        await gate.leave()
        if let image { cache.setObject(image, forKey: key(url, side), cost: image.bytesPerRow * image.height) }
        return image
    }

    @concurrent
    nonisolated private static func read(_ url: URL, side: Int) async -> CGImage? {
        try? Converter.thumbnail(of: url, maxPixelSize: side)
    }
}

private actor Gate {
    private var free: Int
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) { free = limit }

    func enter() async {
        if free > 0 { free -= 1 } else { await withCheckedContinuation { waiting.append($0) } }
    }

    func leave() {
        if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() }
    }
}
