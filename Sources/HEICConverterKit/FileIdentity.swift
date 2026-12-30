import Foundation

/// The file itself, whatever path leads to it: case variants, symlinks and hard links are equal.
struct FileIdentity: Hashable, Sendable {
    let device: dev_t
    let inode: ino_t

    init?(_ url: URL) {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        device = info.st_dev
        inode = info.st_ino
    }
}

/// The content of a file as far as it can be told without reading it.
struct FileStamp: Equatable, Sendable {
    let file: FileIdentity
    let size: off_t
    let seconds: Int
    let nanoseconds: Int

    init?(_ url: URL) {
        var info = stat()
        guard let file = FileIdentity(url), stat(url.path, &info) == 0 else { return nil }
        self.file = file
        size = info.st_size
        seconds = info.st_mtimespec.tv_sec
        nanoseconds = info.st_mtimespec.tv_nsec
    }
}

/// A place in a folder, usable for files that do not exist yet.
struct PathKey: Hashable, Sendable {
    let directory: FileIdentity?
    let name: String

    init(_ url: URL, ignoringCase: Bool = true) {
        let url = url.standardizedFileURL
        directory = FileIdentity(url.deletingLastPathComponent())
        let raw = (directory == nil ? url.path : url.lastPathComponent).precomposedStringWithCanonicalMapping
        name = ignoringCase ? raw.lowercased() : raw
    }
}

/// True for anything occupying the path, including a dangling symlink.
func entryExists(_ url: URL) -> Bool {
    var info = stat()
    return lstat(url.path, &info) == 0
}
