import Foundation
import HEICConverterKit

/// The choices of the settings panel, remembered between launches.
struct Preferences: Equatable {
    enum Destination: Equatable {
        case nextToOriginal
        case downloads
        case folder(URL)
    }

    var format = OutputFormat.jpeg
    /// Percent.
    var quality = 80
    var destination = Destination.nextToOriginal
    var existing = ExistingFilePolicy.ask
    var keepLocation = true
    var showsList = false

    var conversion: ConversionSettings {
        let folder: URL? = switch destination {
        case .nextToOriginal: nil
        case .downloads: .downloadsDirectory
        case .folder(let url): url
        }
        return ConversionSettings(format: format, quality: Double(quality) / 100, keepLocation: keepLocation,
                                  outputDir: folder, existing: existing)
    }

    init() {}

    init(from defaults: UserDefaults) {
        format = defaults.string(forKey: "format").flatMap(OutputFormat.init) ?? format
        if let saved = defaults.object(forKey: "quality") as? Int { quality = min(100, max(10, saved)) }
        existing = defaults.string(forKey: "existing").flatMap(ExistingFilePolicy.init) ?? existing
        keepLocation = defaults.object(forKey: "keepLocation") as? Bool ?? keepLocation
        showsList = defaults.bool(forKey: "showsList")
        switch defaults.string(forKey: "destination") {
        case "downloads": destination = .downloads
        case "folder":
            if let path = defaults.string(forKey: "folder") {
                destination = .folder(URL(filePath: path, directoryHint: .isDirectory))
            }
        default: break
        }
    }

    func save(to defaults: UserDefaults) {
        defaults.set(format.rawValue, forKey: "format")
        defaults.set(quality, forKey: "quality")
        defaults.set(existing.rawValue, forKey: "existing")
        defaults.set(keepLocation, forKey: "keepLocation")
        defaults.set(showsList, forKey: "showsList")
        switch destination {
        case .nextToOriginal: defaults.set("near", forKey: "destination")
        case .downloads: defaults.set("downloads", forKey: "destination")
        case .folder(let url):
            defaults.set("folder", forKey: "destination")
            defaults.set(url.path, forKey: "folder")
        }
    }
}

/// What the size of a result depends on.
struct Encoding: Hashable {
    let format: OutputFormat
    let quality: Double

    init(_ settings: ConversionSettings) {
        format = settings.format
        quality = settings.format.supportsQuality ? settings.quality : 1
    }
}

extension ConversionSettings {
    /// Whether both lead to the same file with the same content.
    func givesSameResult(as other: ConversionSettings) -> Bool {
        Encoding(self) == Encoding(other) && keepLocation == other.keepLocation && outputDir == other.outputDir
    }
}
