import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

enum TestSupport {
    static func tempDir() -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        } catch {
            preconditionFailure("cannot create a temporary folder: \(error)")
        }
        return d
    }

    /// Writes a real HEIC file of the given size.
    static func makeHEIC(at url: URL, width: Int = 64, height: Int = 48, noise: Bool = false,
                         properties: [CFString: Any] = [:]) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.9, green: 0.2, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if noise, let d = ctx.data?.assumingMemoryBound(to: UInt8.self) {
            var x: UInt32 = 12345   // deterministic noise
            for i in 0..<(ctx.bytesPerRow * height) {
                x = x &* 1664525 &+ 1013904223
                d[i] = (i % 4 == 3) ? 255 : UInt8(truncatingIfNeeded: x >> 24)
            }
        }
        let img = ctx.makeImage()!
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.heic.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, img, properties as CFDictionary)
        precondition(CGImageDestinationFinalize(dest), "cannot create HEIC")
    }

    static func size(of url: URL) -> (Int, Int)? {
        guard let s = CGImageSourceCreateWithURL(url as CFURL, nil),
              let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let width = p[kCGImagePropertyPixelWidth] as? Int,
              let height = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (width, height)
    }

    static func properties(of data: Data) -> [String: Any] {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil) else { return [:] }
        return CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [String: Any] ?? [:]
    }

    static func xmpPaths(of data: Data) -> [String] {
        var paths: [String] = []
        guard let s = CGImageSourceCreateWithData(data as CFData, nil),
              let m = CGImageSourceCopyMetadataAtIndex(s, 0, nil) else { return [] }
        CGImageMetadataEnumerateTagsUsingBlock(m, nil, nil) { path, _ in paths.append(path as String); return true }
        return paths
    }
}
