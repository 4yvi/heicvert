import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum Converter {
    public static let defaultQuality = 0.9

    /// Converts one image. The original is never touched, even with `overwrite`; neither is any other
    /// existing HEIC file, unless it is named `*-compressed.heic`.
    /// `quality` (0.01...1.0) matters only for lossy formats (JPEG, HEIC).
    @discardableResult
    public static func convert(input: URL, output: URL, format: OutputFormat = .png, quality: Double = defaultQuality,
                               overwrite: Bool = false, keepLocation: Bool = true) throws -> URL {
        guard FileManager.default.fileExists(atPath: input.path) else { throw ConverterError.fileNotFound(input.path) }
        func checkOutput() throws {
            if PathKey(input) == PathKey(output) || FileIdentity(input) == FileIdentity(output) {
                throw ConverterError.outputIsSource(output.path)
            }
            if !overwrite && entryExists(output) { throw ConverterError.outputExists(output.path) }
            if OutputNamer.isForeignOriginal(output) { throw ConverterError.outputIsSource(output.path) }
        }
        try checkOutput()
        let data = try encode(input: input, format: format, quality: quality, keepLocation: keepLocation)
        try checkOutput()
        try FileWriter.write(data, to: output, replacing: overwrite)
        return output
    }

    /// Encodes into memory. Without `maxPixelSize` these are exactly the bytes a conversion writes.
    /// EXIF orientation is applied to the pixels.
    public static func encode(input: URL, format: OutputFormat, quality: Double = defaultQuality,
                              maxPixelSize: Int? = nil, keepLocation: Bool = true) throws -> Data {
        try autoreleasepool {
            let source = try open(input)
            let index = CGImageSourceGetPrimaryImageIndex(source)
            let (longSide, orientation) = layout(source, index)
            guard let image = uprightImage(source, index, maxPixelSize: min(longSide, max(1, maxPixelSize ?? longSide)))
            else { throw ConverterError.notAnImage(input.path) }

            let metadata = ImageMetadata(source: source, index: index, width: image.width, height: image.height,
                                         keepLocation: keepLocation)
            var properties = metadata.properties
            if format.supportsQuality {
                properties[kCGImageDestinationLossyCompressionQuality] = min(1.0, max(0.01, quality))
            }
            if format == .jpeg {   // JPEG has no transparency
                properties[kCGImageDestinationBackgroundColor] = CGColor(gray: 1, alpha: 1)
            }
            let gainMap = format == .png ? nil : GainMap(source: source, index: index, orientation: orientation)

            func encoded(with gainMap: GainMap?) -> Data? {
                let data = NSMutableData()
                guard let destination = CGImageDestinationCreateWithData(
                    data, format.utType.identifier as CFString, 1, nil) else { return nil }
                CGImageDestinationAddImageAndMetadata(destination, image, metadata.xmp, properties as CFDictionary)
                if let gainMap { CGImageDestinationAddAuxiliaryDataInfo(destination, gainMap.type, gainMap.info) }
                return CGImageDestinationFinalize(destination) ? data as Data : nil
            }
            // A gain map ImageIO refuses to write should not cost the whole photo.
            guard let data = encoded(with: gainMap) ?? (gainMap == nil ? nil : encoded(with: nil))
            else { throw ConverterError.encodeFailed(input.path) }
            return data
        }
    }

    /// An upright preview. Uses the one embedded in the file when it is large enough.
    public static func thumbnail(of input: URL, maxPixelSize: Int) throws -> CGImage {
        try autoreleasepool {
            let source = try open(input)
            let index = CGImageSourceGetPrimaryImageIndex(source)
            let size = min(layout(source, index).longSide, max(1, maxPixelSize))
            if let embedded = uprightImage(source, index, maxPixelSize: size, allowEmbedded: true),
               max(embedded.width, embedded.height) >= size { return embedded }
            guard let image = uprightImage(source, index, maxPixelSize: size)
            else { throw ConverterError.notAnImage(input.path) }
            return image
        }
    }

    /// Default place for the result: next to the original or in `outputDir`.
    /// If that is the original itself or another HEIC photo, `-compressed` is added to the name.
    public static func outputURL(for input: URL, outputDir: URL? = nil, format: OutputFormat = .png) -> URL {
        var namer = OutputNamer()
        namer.addInput(input)
        return namer.output(for: input, directory: outputDir, format: format)
    }

    private static func open(_ input: URL) throws -> CGImageSource {
        guard FileManager.default.fileExists(atPath: input.path) else { throw ConverterError.fileNotFound(input.path) }
        guard let source = CGImageSourceCreateWithURL(input as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0 else { throw ConverterError.notAnImage(input.path) }
        return source
    }

    private static func uprightImage(_ source: CGImageSource, _ index: Int, maxPixelSize: Int,
                                     allowEmbedded: Bool = false) -> CGImage? {
        let creation = allowEmbedded ? kCGImageSourceCreateThumbnailFromImageIfAbsent
                                     : kCGImageSourceCreateThumbnailFromImageAlways
        return CGImageSourceCreateThumbnailAtIndex(source, index, [
            creation: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }

    private static func layout(_ source: CGImageSource, _ index: Int) -> (longSide: Int, orientation: Int) {
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
        let side = max(props[kCGImagePropertyPixelWidth] as? Int ?? 0, props[kCGImagePropertyPixelHeight] as? Int ?? 0)
        return (side > 0 ? side : 16384, props[kCGImagePropertyOrientation] as? Int ?? 1)
    }
}
