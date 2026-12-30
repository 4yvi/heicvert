import XCTest
@testable import HEIC2PNGApp
@testable import HEICConverterKit

final class PhotoListTests: XCTestCase {
    private var dir: URL!
    private let jpeg = ConversionSettings(format: .jpeg, quality: 0.8)
    private let png = ConversionSettings(format: .png, quality: 0.8)

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func makeList(_ names: String...) -> PhotoList {
        var list = PhotoList()
        XCTAssertEqual(list.add(names.map { (dir.appendingPathComponent($0), 1000) }).count, names.count)
        return list
    }

    /// Plays the part of the queue: hands the photo over and brings the outcome.
    @discardableResult
    private func run(_ list: inout PhotoList, _ index: Int, _ settings: ConversionSettings,
                     _ outcome: (URL) -> ConversionItem.State) -> ConversionItem {
        var item = ConversionItem(input: list.photos[index].url, settings: settings)
        list.apply(item)
        item.state = .running
        list.apply(item)
        item.state = outcome(item.input)
        list.apply(item)
        return item
    }

    private func write(_ input: URL, _ settings: ConversionSettings) throws -> ConversionItem.State {
        let output = Converter.outputURL(for: input, format: settings.format)
        try Data("result".utf8).write(to: output)
        return .done(output: output, inputBytes: 1000, outputBytes: 6)
    }

    func testAddSkipsPhotosAlreadyListed() {
        var list = makeList("a.heic")
        let same = dir.appendingPathComponent("a.heic"), new = dir.appendingPathComponent("b.heic")
        XCTAssertEqual(list.add([(same, 1), (new, 1), (new, 1)]).count, 1)
        XCTAssertEqual(list.photos.map(\.name), ["a.heic", "b.heic"])
    }

    func testDonePhotoNeedsConversionOnlyWithOtherSettings() throws {
        var list = makeList("a.heic")
        list.queueAll(jpeg)
        let result = try write(list.photos[0].url, jpeg)
        run(&list, 0, jpeg) { _ in result }
        XCTAssertFalse(list.isRunning)

        var other = jpeg
        other.existing = .replace
        XCTAssertFalse(list.needsConversion(list.photos[0], other))
        XCTAssertTrue(list.needsConversion(list.photos[0], png))
        other.keepLocation = false
        XCTAssertTrue(list.needsConversion(list.photos[0], other))

        // PNG has no quality to change.
        list.queueAll(png)
        run(&list, 0, png) { _ in .done(output: dir.appendingPathComponent("a.png"), inputBytes: 1000, outputBytes: 9) }
        var finer = png
        finer.quality = 1
        XCTAssertFalse(list.needsConversion(list.photos[0], finer))
    }

    func testAnswerCountsUntilThePlaceChanges() {
        var list = makeList("a.heic", "b.heic")
        list.queueAll(jpeg)
        XCTAssertEqual(list.takeUnsubmitted().count, 2)
        for index in 0...1 { run(&list, index, jpeg) { .exists($0) } }
        XCTAssertFalse(list.needsConversion(list.photos[0], jpeg), "it waits for the answer")

        list.queue(list.photos[0].id, answer: .keepBoth)
        XCTAssertEqual(list.takeUnsubmitted().map(\.name), ["a.heic"], "the other one still waits")
        XCTAssertEqual(list.photos[0].answer, .keepBoth)
        run(&list, 0, jpeg) { .exists($0) }

        list.settingsChanged(from: jpeg, to: png)
        XCTAssertEqual(list.photos.map(\.state), [.waiting, .waiting])
        XCTAssertNil(list.photos[0].answer)
    }

    func testUndoBringsPhotosBackToTheirPlaces() {
        var list = makeList("a.heic", "b.heic", "c.heic")
        list.remove(list.photos[1].id)
        XCTAssertEqual(list.photos.map(\.name), ["a.heic", "c.heic"])
        list.undo()
        XCTAssertEqual(list.photos.map(\.name), ["a.heic", "b.heic", "c.heic"])

        // The photo in work is finished although the list has been cleared.
        var item = ConversionItem(input: list.photos[0].url, settings: jpeg)
        list.apply(item)
        list.clear()
        XCTAssertTrue(list.photos.isEmpty)
        item.state = .failed(.notAnImage("a"))
        list.apply(item)
        list.undo()
        XCTAssertEqual(list.photos.map(\.state), [.failed(.notAnImage("a")), .waiting, .waiting])
    }

    func testCancelledPhotoWaitsAgainUnlessHandedOverAnew() {
        var list = makeList("a.heic")
        list.queueAll(jpeg)
        _ = list.takeUnsubmitted()
        var old = ConversionItem(input: list.photos[0].url, settings: jpeg)
        list.apply(old)
        let new = ConversionItem(input: list.photos[0].url, settings: png)
        old.state = .cancelled
        list.apply(old)
        XCTAssertEqual(list.photos[0].state, .waiting)
        list.apply(new)
        XCTAssertEqual(list.photos[0].state, .queued)
        list.apply(old)
        XCTAssertEqual(list.photos[0].state, .queued, "a late word about the old item")
    }

    func testEstimateComesFromRealResultsOnly() throws {
        var list = makeList("a.heic", "b.heic")
        var sizes = SizeBook()
        sizes.update(list, jpeg)
        XCTAssertNil(sizes.totals.after)
        let result = try write(list.photos[0].url, jpeg)
        run(&list, 0, jpeg) { _ in result }
        sizes.update(list, jpeg)
        XCTAssertEqual(sizes.totals, .init(before: 2000, after: 12, isExact: false))
        sizes.update(list, png)
        XCTAssertNil(sizes.totals.after)
    }
}
