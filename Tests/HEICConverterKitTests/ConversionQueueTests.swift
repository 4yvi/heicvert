import XCTest
@testable import HEICConverterKit

final class ConversionQueueTests: XCTestCase {
    var dir: URL!
    override func setUp() { dir = TestSupport.tempDir() }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func photo(_ name: String, size: Int = 8) -> URL {
        let url = dir.appendingPathComponent(name)
        TestSupport.makeHEIC(at: url, width: size, height: size, noise: true)
        return url
    }

    func testBatchStatuses() async throws {
        _ = photo("ok.heic")
        try "bad".write(to: dir.appendingPathComponent("bad.heic"), atomically: true, encoding: .utf8)
        let items = await runToEnd([dir], .init(format: .jpeg, quality: 0.5))
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].state, .failed(.notAnImage(items[0].input.path)))
        guard case .done(let output, let before, let after) = items[1].state else { return XCTFail("not converted") }
        XCTAssertEqual(output.lastPathComponent, "ok.jpg")
        XCTAssertEqual(before, try Data(contentsOf: items[1].input).count)
        XCTAssertEqual(after, try Data(contentsOf: output).count)
    }

    func testAskHoldsOneFileUntilAnswered() async throws {
        let files = [photo("a.heic"), photo("b.heic"), photo("c.heic")]
        let old = Data("old".utf8)
        for name in ["a.png", "b.png"] { try old.write(to: dir.appendingPathComponent(name)) }
        let queue = ConversionQueue()
        await queue.add(files)
        var items = await settle(queue)
        guard case .exists = items[0].state, case .exists = items[1].state else { return XCTFail("must ask") }
        XCTAssertEqual(items[2].outputName, "c.png")
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("a.png")), old)

        await queue.resolve(items[0].id, with: .replace)
        await queue.resolve(items[1].id, with: .keepBoth)
        items = await settle(queue)
        XCTAssertEqual(items.map(\.outputName), ["a.png", "b 2.png", "c.png"])
        XCTAssertNotEqual(try Data(contentsOf: dir.appendingPathComponent("a.png")), old)
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("b.png")), old)
    }

    func testOwnResultIsReplacedWithoutAskingUntilSomeoneChangesIt() async throws {
        let input = photo("a.heic", size: 64), out = dir.appendingPathComponent("out")
        let queue = ConversionQueue()
        var names: [String?] = []
        for quality in [0.9, 0.1] {
            await queue.add([input], settings: .init(format: .heic, quality: quality, outputDir: out))
            names += await settle(queue).map(\.outputName)
        }
        XCTAssertEqual(names, ["a.heic", "a.heic"], "one item is kept for a file")

        let result = out.appendingPathComponent("a.heic"), edited = Data("edited".utf8)
        try edited.write(to: result, options: .atomic)
        await queue.add([input], settings: .init(format: .heic, outputDir: out))
        let items = await settle(queue)
        XCTAssertEqual(items.map(\.state), [.exists(result)])
        XCTAssertEqual(try Data(contentsOf: result), edited)
        await queue.resolve(items[0].id, with: .replace)
        let last = await settle(queue)
        XCTAssertEqual(last.map(\.outputName), ["a.heic"])
    }

    func testCancelStopsBetweenFilesAndQueueStaysUsable() async {
        let files = (0..<4).map { photo("\($0).heic", size: 1500) }
        let queue = ConversionQueue()
        await queue.add(files)
        for await item in queue.updates where item.state == .running { break }
        await queue.cancel()
        var items = await settle(queue)
        XCTAssertEqual(items[0].outputName, "0.png")
        XCTAssertEqual(items.last?.state, .cancelled)

        await queue.add([photo("late.heic")])
        items = await settle(queue)
        XCTAssertEqual(items.last?.outputName, "late.png")
    }
}
