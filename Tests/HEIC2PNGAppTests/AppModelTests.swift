import CoreGraphics
import ImageIO
import XCTest
@testable import HEIC2PNGApp
@testable import HEICConverterKit

/// The list and the real queue together, on real files.
@MainActor
final class AppModelTests: XCTestCase {
    private var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func makePhotos(_ count: Int, side: Int) throws {
        try makePhotos((1...count).map { "\($0).heic" }, side: side)
    }

    private func makePhotos(_ names: [String], side: Int) throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        for name in names {
            let url = dir.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(destination))
        }
    }

    private func wait(_ what: String, until condition: () -> Bool) async throws {
        for _ in 0..<1000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("no \(what)")
    }

    private func outputs(_ ext: String) throws -> Int {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).count { $0.hasSuffix(ext) }
    }

    func testConvertAnswerAndConvertAgain() async throws {
        try makePhotos(3, side: 64)
        try Data("user's".utf8).write(to: dir.appendingPathComponent("2.jpg"))
        try Data("broken".utf8).write(to: dir.appendingPathComponent("4.heic"))
        let model = AppModel(defaults: nil)
        model.add([dir])
        try await wait("photos") { model.photos.count == 4 }
        XCTAssertEqual(model.toast?.text, "4 photos added, 1 other file skipped")

        model.convert()
        try await wait("end") { !model.isRunning }
        XCTAssertEqual(model.photos.map(\.state), [.done, .exists, .done, .failed(.notAnImage(model.photos[3].url.path))])
        XCTAssertEqual(model.convertTitle, "Waiting for your answer")

        model.convert(model.photos[1], answer: .keepBoth)
        try await wait("answer") { model.photos[1].state == .done }
        XCTAssertEqual(model.photos[1].result?.output.lastPathComponent, "2 2.jpg")
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("2.jpg")), Data("user's".utf8))

        model.preferences.quality = 40
        XCTAssertEqual(model.convertTitle, "Convert again as JPEG")
        model.convert()
        try await wait("end") { !model.isRunning }
        XCTAssertEqual(model.photos.map(\.state)[0...2], [.done, .done, .done])
        XCTAssertEqual(try outputs(".jpg"), 4, "own results are replaced")
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("2.jpg")), Data("user's".utf8))
    }

    func testChangesWhileConverting() async throws {
        try makePhotos(8, side: 1500)
        let model = AppModel(defaults: nil)
        model.preferences.format = .png
        model.add([dir])
        try await wait("photos") { model.photos.count == 8 }
        model.convert()
        try await wait("start") { model.photos.contains { $0.state == .done } }
        model.remove(model.photos[7])
        model.stop()
        try await wait("stop") { !model.isRunning }
        let done = model.photos.count { $0.state == .done }
        XCTAssertLessThan(done, 7)
        XCTAssertEqual(try outputs(".png"), done)
        XCTAssertEqual(model.photos.count { $0.state == .waiting }, 7 - done)

        model.convert()
        model.preferences.format = .jpeg
        try await wait("end") { !model.isRunning && !model.photos.contains { $0.state == .waiting } }
        XCTAssertTrue(model.photos.allSatisfy { $0.state == .done })
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("8.jpg").path))
    }

    func testReplaceSparesPhotoAddedAfterTheQuestion() async throws {
        try makePhotos(["A/b.heic", "C/b.heic", "X/b.heic", "X/b-compressed 2.heic", "X/b-compressed 3.heic"], side: 32)
        let taken = dir.appendingPathComponent("X/b-compressed 2.heic"), next = dir.appendingPathComponent("X/b-compressed 3.heic")
        let before = try [taken, next].map { try Data(contentsOf: $0) }
        let model = AppModel(defaults: nil)
        model.preferences.format = .heic
        model.preferences.quality = 10
        model.preferences.destination = .folder(dir.appendingPathComponent("X"))
        model.add(["A/b.heic", "C/b.heic"].map(dir.appendingPathComponent))
        try await wait("photos") { model.photos.count == 2 }
        model.convert()
        try await wait("question") { !model.isRunning }
        XCTAssertEqual(model.photos.map(\.state), [.done, .exists])

        // Through a link, so that the path tells nothing.
        let link = dir.appendingPathComponent("link.heic")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: taken)
        model.add([link])
        try await wait("third photo") { model.photos.count == 3 }
        model.convert(model.photos[1], answer: .replace)
        try await wait("answer") { !model.isRunning }
        XCTAssertEqual(model.photos[1].result?.output.lastPathComponent, "b-compressed 4.heic")
        XCTAssertEqual(try [taken, next].map { try Data(contentsOf: $0) }, before)
    }

    func testAnotherFolderRevivesPhotosThatCouldNotBeSaved() async throws {
        try makePhotos(1, side: 32)
        let file = dir.appendingPathComponent("note.txt")
        try Data().write(to: file)
        let model = AppModel(defaults: nil)
        model.preferences.destination = .folder(file.appendingPathComponent("Album"))
        model.add([dir.appendingPathComponent("1.heic")])
        try await wait("photo") { !model.photos.isEmpty }
        model.convert()
        try await wait("failure") { !model.isRunning }
        guard case .failed(let error) = model.photos[0].state else { return XCTFail("must fail") }
        XCTAssertEqual(error.shortText, "Cannot save to Album")
        XCTAssertTrue(model.canConvert)
        XCTAssertEqual(model.convertTitle, "Try again")

        model.preferences.destination = .nextToOriginal
        XCTAssertEqual(model.convertTitle, "Convert 1 photo")
        model.convert()
        try await wait("result") { model.photos[0].state == .done }
    }

    func testAddingAfterClearAndUndoStartsNothing() async throws {
        try makePhotos(4, side: 2500)
        let model = AppModel(defaults: nil)
        model.preferences.format = .png
        model.add((1...3).map { dir.appendingPathComponent("\($0).heic") })
        try await wait("photos") { model.photos.count == 3 }
        model.convert()
        try await wait("start") { model.photos[0].state == .running }
        model.clear()
        model.undo()
        XCTAssertEqual(model.photos[0].state, .running)
        model.add([dir.appendingPathComponent("4.heic")])
        try await wait("fourth photo") { model.photos.count == 4 }
        XCTAssertTrue(model.isStopping, "the test is about a photo that is still in work")
        try await wait("stop") { !model.isRunning }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(model.photos.map(\.state), [.done, .waiting, .waiting, .waiting])
        XCTAssertEqual(try outputs(".png"), 1)
    }
}
