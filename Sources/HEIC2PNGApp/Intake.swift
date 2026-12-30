import Foundation
import HEICConverterKit

/// Finds the photos among files and folders given to the app.
enum Intake {
    struct Found: Sendable {
        var files: [(url: URL, bytes: Int)] = []
        /// Other files, given directly or lying in the folders.
        var skipped = 0
    }

    @concurrent
    static func find(_ urls: [URL], for format: OutputFormat) async -> Found {
        let files = FileScanner.scan(urls, recursive: true, skippingCompressed: format == .heic).map { url in
            let size = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.fileSizeKey]).fileSize
            return (url: url, bytes: size ?? 0)
        }
        return Found(files: files, skipped: urls.reduce(0) { $0 + others(in: $1) })
    }

    private static func others(in url: URL) -> Int {
        guard isFolder(url) else { return FileScanner.isHEIC(url) ? 0 : 1 }
        let found = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                                   options: [.skipsHiddenFiles, .skipsPackageDescendants])
        var count = 0
        while let file = found?.nextObject() as? URL {
            if !FileScanner.isHEIC(file), (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                count += 1
            }
        }
        return count
    }

    static func isFolder(_ url: URL) -> Bool {
        url.hasDirectoryPath || (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }
}

/// What the window says while files are held over it.
struct DropOffer: Equatable {
    var photos = 0
    var others = 0
    /// Not looked into before they are dropped: macOS could ask for access to them.
    var folders = 0

    init(photos: Int = 0, others: Int = 0, folders: Int = 0) {
        (self.photos, self.others, self.folders) = (photos, others, folders)
    }

    init(_ urls: [URL]) {
        for url in urls {
            if Intake.isFolder(url) { folders += 1 } else if FileScanner.isHEIC(url) { photos += 1 } else { others += 1 }
        }
    }

    var isEmpty: Bool { photos == 0 && folders == 0 }

    var title: String {
        if folders > 0 { return "Drop to add photos" }
        return photos > 0 ? "Drop to add \(countText(photos))" : "No HEIC photos here"
    }

    var detail: String {
        let skipped = others == 0 ? nil
            : "\(countText(others, isEmpty ? "file" : "other file")) \(others == 1 ? "is" : "are") not HEIC and will be skipped"
        let search = folders == 0 ? nil : "Every HEIC photo in the \(folders == 1 ? "folder" : "folders") will be added"
        return [search, skipped].compactMap(\.self).joined(separator: "\n")
    }
}
