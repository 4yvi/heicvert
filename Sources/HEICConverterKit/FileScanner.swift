import Foundation

public enum FileScanner {
    public static let extensions: Set<String> = ["heic", "heif"]

    public static func isHEIC(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    /// Expands files and folders into a list of HEIC files without duplicates, keeping the order.
    /// `skippingCompressed` leaves out earlier `*-compressed.heic` results found in folders;
    /// a file that is named explicitly is always included.
    public static func scan(_ inputs: [URL], recursive: Bool = false, skippingCompressed: Bool = false) -> [URL] {
        scan(inputs, recursive: recursive, skippingCompressed: skippingCompressed, outputDir: nil)
    }

    /// `outputDir` is not searched when it lies inside one of the input folders: it holds earlier results.
    static func scan(_ inputs: [URL], recursive: Bool, skippingCompressed: Bool, outputDir: URL?) -> [URL] {
        let skipped = outputDir.flatMap(FileIdentity.init)
        let fm = FileManager.default
        var result: [URL] = []
        var seen = Set<PathAndFile>()
        func add(_ url: URL) {
            if seen.insert(PathAndFile(path: PathKey(url), file: FileIdentity(url))).inserted { result.append(url) }
        }

        for url in inputs {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                if isHEIC(url) { add(url) }
                continue
            }
            var options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
            if !recursive { options.insert(.skipsSubdirectoryDescendants) }
            var found: [URL] = []
            if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: nil, options: options) {
                for case let file as URL in enumerator {
                    if isHEIC(file) {
                        if !(skippingCompressed && isCompressedResult(file)) { found.append(file) }
                    } else if let skipped, file.hasDirectoryPath, FileIdentity(file) == skipped {
                        enumerator.skipDescendants()
                    }
                }
            }
            found
                .sorted { $0.path < $1.path }
                .forEach(add)
        }
        return result
    }

    static func isCompressedResult(_ url: URL) -> Bool {
        url.lastPathComponent.range(of: OutputNamer.compressedSuffix + #"( \d+)?\.heic$"#,
                                    options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The path alone would merge `A.heic` and `a.heic` on a case-sensitive volume.
    private struct PathAndFile: Hashable {
        let path: PathKey
        let file: FileIdentity?
    }
}
