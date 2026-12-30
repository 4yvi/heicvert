import XCTest
@testable import HEICConverterKit

/// The original and earlier results must survive every combination of settings.
final class SafetyTests: XCTestCase {
    var dir: URL!
    override func setUp() { dir = TestSupport.tempDir() }
    override func tearDown() {
        chmod(dir.path, 0o755)
        try? FileManager.default.removeItem(at: dir)
    }

    func testOverwriteNeverReplacesOriginal() async throws {
        let src = dir.appendingPathComponent("IMG_1.HEIC")
        TestSupport.makeHEIC(at: src)
        let hardLink = dir.appendingPathComponent("link.heic")
        try FileManager.default.linkItem(at: src, to: hardLink)
        let before = try Data(contentsOf: src)

        let items = await runToEnd([src], .init(format: .heic, existing: .replace))
        XCTAssertEqual(items.first?.outputName, "IMG_1-compressed.heic")
        for path in [dir.appendingPathComponent("IMG_1.heic"), hardLink] {
            XCTAssertThrowsError(try Converter.convert(input: src, output: path, format: .heic, overwrite: true))
        }
        XCTAssertEqual(try Data(contentsOf: src), before)
    }

    func testResultNeverReplacesAnotherInput() async throws {
        let heif = dir.appendingPathComponent("a.heif"), heic = dir.appendingPathComponent("a.heic")
        TestSupport.makeHEIC(at: heif)
        TestSupport.makeHEIC(at: heic, width: 32, height: 32)
        let before = try Data(contentsOf: heic)
        let items = await runToEnd([heif, heic], .init(format: .heic, existing: .replace))
        XCTAssertEqual(items.map(\.outputName), ["a-compressed.heic", "a-compressed 2.heic"])
        XCTAssertEqual(try Data(contentsOf: heic), before)
    }

    func testReplaceKeepsPhotoOutsideTheBatch() async throws {
        let heif = dir.appendingPathComponent("a.heif"), other = dir.appendingPathComponent("a.heic")
        TestSupport.makeHEIC(at: heif)
        TestSupport.makeHEIC(at: other, width: 32, height: 32)
        let before = try Data(contentsOf: other)
        for _ in 1...2 {   // the second run replaces its own earlier result
            let items = await runToEnd([heif], .init(format: .heic, existing: .replace))
            XCTAssertEqual(items.map(\.outputName), ["a-compressed.heic"])
        }
        XCTAssertThrowsError(try Converter.convert(input: heif, output: other, format: .heic, overwrite: true))
        XCTAssertEqual(try Data(contentsOf: other), before)
    }

    func testResultMovedByTheUserIsNotReplaced() async throws {
        let folders = ["A", "B", "X", "Y"].map { dir.appendingPathComponent($0) }
        for folder in folders { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let first = folders[0].appendingPathComponent("a.heic"), second = folders[1].appendingPathComponent("a.heic")
        TestSupport.makeHEIC(at: first)
        TestSupport.makeHEIC(at: second, width: 32, height: 32)
        let queue = ConversionQueue()
        await queue.add([first], settings: .init(format: .heic, outputDir: folders[2], existing: .replace))
        _ = await settle(queue)
        let moved = folders[3].appendingPathComponent("a.heic")
        try FileManager.default.moveItem(at: folders[2].appendingPathComponent("a.heic"), to: moved)
        let before = try Data(contentsOf: moved)
        await queue.add([second], settings: .init(format: .heic, outputDir: folders[3], existing: .replace))
        _ = await settle(queue)
        XCTAssertEqual(try Data(contentsOf: moved), before)
    }

    func testOutputFolderInsideInputIsNotSearched() async {
        TestSupport.makeHEIC(at: dir.appendingPathComponent("a.heic"))
        TestSupport.makeHEIC(at: dir.appendingPathComponent("sub/b.heic"))
        let out = dir.appendingPathComponent("out")
        for _ in 1...2 {
            let items = await runToEnd([dir], .init(format: .heic, outputDir: out, existing: .replace))
            XCTAssertEqual(items.map(\.input.lastPathComponent), ["a.heic", "b.heic"])
        }
    }

    func testSameNamesInBatchAreNumbered() async {
        let files = ["x/a.heic", "x/a.heif", "y/a.heic"].map { dir.appendingPathComponent($0) }
        files.forEach { TestSupport.makeHEIC(at: $0) }
        let items = await runToEnd(files, .init(outputDir: dir.appendingPathComponent("new/out"), existing: .replace))
        XCTAssertEqual(items.map(\.outputName), ["a.png", "a 2.png", "a 3.png"])
    }

    func testFailedWriteKeepsPreviousFileAndLeavesNoTemporaries() throws {
        let src = dir.appendingPathComponent("a.heic"), taken = dir.appendingPathComponent("a.png")
        TestSupport.makeHEIC(at: src)
        // A folder in place of the result makes the final rename fail after the data is written.
        try FileManager.default.createDirectory(at: taken, withIntermediateDirectories: true)
        XCTAssertThrowsError(try Converter.convert(input: src, output: taken, overwrite: true)) {
            XCTAssertEqual($0 as? ConverterError, .writeFailed(taken.path))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted(), ["a.heic", "a.png"])

        let old = dir.appendingPathComponent("old.jpg")
        try Data("old".utf8).write(to: old)
        chmod(dir.path, 0o555)
        XCTAssertThrowsError(try Converter.convert(input: src, output: old, format: .jpeg, overwrite: true))
        XCTAssertEqual(try Data(contentsOf: old), Data("old".utf8))
    }
}

func runToEnd(_ urls: [URL], _ settings: ConversionSettings) async -> [ConversionItem] {
    let queue = ConversionQueue()
    await queue.add(urls, settings: settings)
    return await settle(queue)
}

/// Reads updates until nothing is waiting or running.
func settle(_ queue: ConversionQueue) async -> [ConversionItem] {
    for await _ in queue.updates {
        let items = await queue.items
        if items.allSatisfy(\.isSettled) { return items }
    }
    return []
}

extension ConversionItem {
    var outputName: String? {
        if case .done(let url, _, _) = state { return url.lastPathComponent }
        return nil
    }
}
