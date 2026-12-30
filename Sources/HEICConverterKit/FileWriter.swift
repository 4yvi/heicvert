import Foundation

enum FileWriter {
    static func createDirectory(for output: URL) throws {
        do {
            try FileManager.default.createDirectory(at: output.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
        } catch { throw ConverterError.writeFailed(output.path) }
    }

    /// Writes next to the destination and renames, so a failure leaves the previous file intact.
    static func write(_ data: Data, to output: URL, replacing: Bool) throws {
        try createDirectory(for: output)
        let temporary = output.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        defer { unlink(temporary.path) }   // a no-op after a successful rename
        do {
            try data.write(to: temporary, options: .withoutOverwriting)
        } catch {
            throw ConverterError.writeFailed(output.path)
        }

        if !replacing {
            if renamex_np(temporary.path, output.path, UInt32(RENAME_EXCL)) == 0 { return }
            // Some file systems have no exclusive rename.
            guard errno == ENOTSUP, !entryExists(output) else {
                throw entryExists(output) ? ConverterError.outputExists(output.path) : .writeFailed(output.path)
            }
        }
        guard rename(temporary.path, output.path) == 0 else { throw ConverterError.writeFailed(output.path) }
    }
}
