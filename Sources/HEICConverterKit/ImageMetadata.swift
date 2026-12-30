import Foundation
import ImageIO

/// Metadata of the original adjusted for a result whose pixels are already upright.
struct ImageMetadata {
    var properties: [CFString: Any] = [:]
    var xmp: CGImageMetadata?

    /// These describe the container of the original, not the photo.
    private static let containerKeys: Set<String> = ["{HEICS}", "{HEIF}", "{AVIS}", "{JFIF}", "{PNG}", "{GIF}", "{WebP}"]
    private static let layoutKeys: Set<String> = ["TileWidth", "TileLength", "ImageWidth", "ImageLength"]

    init(source: CGImageSource, index: Int, width: Int, height: Int, keepLocation: Bool) {
        let original = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] ?? [:]
        let turned = (original["Orientation"] as? Int ?? 1) != 1
        let resized = max(width, height) != max(original["PixelWidth"] as? Int ?? 0, original["PixelHeight"] as? Int ?? 0)

        // Regions are in the coordinates of the unrotated original.
        func isStale(_ name: String) -> Bool {
            Self.layoutKeys.contains(name) || (name == "SubjectArea" && (turned || resized))
                || (name == "Regions" && turned)
        }
        func isDropped(_ name: String) -> Bool { isStale(name) || (!keepLocation && Self.isLocation(name)) }

        for (key, value) in original {
            guard key.hasPrefix("{"), !Self.containerKeys.contains(key), let values = value as? [String: Any],
                  keepLocation || (key != "{GPS}" && (!key.hasPrefix("{Maker") || key == "{MakerApple}")) else { continue }
            properties[key as CFString] = values.filter { !isDropped($0.key) }
        }
        for key in [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight] { properties[key] = original[key as String] }
        properties[kCGImagePropertyOrientation] = 1
        set(kCGImagePropertyTIFFOrientation, 1, in: kCGImagePropertyTIFFDictionary)
        set(kCGImagePropertyExifPixelXDimension, width, in: kCGImagePropertyExifDictionary)
        set(kCGImagePropertyExifPixelYDimension, height, in: kCGImagePropertyExifDictionary)

        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, index, nil),
              let copy = CGImageMetadataCreateMutableCopy(metadata) else { return }
        var dropped: [CFString] = []
        CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, nil) { path, _ in
            let name = (path as String).split(separator: ":").last.map(String.init) ?? ""
            if isDropped(name) || (!keepLocation && (path as String).hasPrefix("geo:")) { dropped.append(path) }
            return true
        }
        for path in dropped { CGImageMetadataRemoveTagWithPath(copy, nil, path) }
        for (path, value) in [("tiff:Orientation", 1), ("exif:PixelXDimension", width), ("exif:PixelYDimension", height)] {
            CGImageMetadataSetValueWithPath(copy, nil, path as CFString, "\(value)" as CFString)
        }
        xmp = copy
    }

    /// Covers EXIF, IPTC and XMP names. Removing a field too many is better than leaking a place.
    static func isLocation(_ name: String) -> Bool {
        let name = name.lowercased()
        return ["gps", "location", "city", "country", "state", "province", "worldregion", "latitude", "longitude",
                "makernote"].contains { name.contains($0) }
    }

    private mutating func set(_ key: CFString, _ value: Int, in dictionary: CFString) {
        var values = properties[dictionary] as? [String: Any] ?? [:]
        values[key as String] = value
        properties[dictionary] = values
    }
}
