import XCTest
import CoreImage
import ImageIO
@testable import HEICConverterKit

final class MetadataTests: XCTestCase {
    var dir: URL!
    var src: URL!
    override func setUp() {
        dir = TestSupport.tempDir()
        src = dir.appendingPathComponent("a.heic")
        TestSupport.makeHEIC(at: src, width: 64, height: 48, properties: [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:07:01 12:00:00"],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "Test Camera"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 10.5, kCGImagePropertyGPSLatitudeRef: "N"],
            kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCCity: "Sampleville",
                                             kCGImagePropertyIPTCCaptionAbstract: "Caption"],
        ])
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testMetadataIsKeptAndMatchesUprightPixels() throws {
        for format in OutputFormat.allCases {
            let p = TestSupport.properties(of: try Converter.encode(input: src, format: format))
            let exif = p["{Exif}"] as? [String: Any]
            XCTAssertEqual(exif?["DateTimeOriginal"] as? String, "2026:07:01 12:00:00", format.title)
            XCTAssertEqual((p["{TIFF}"] as? [String: Any])?["Model"] as? String, "Test Camera", format.title)
            XCTAssertEqual((p["{GPS}"] as? [String: Any])?["Latitude"] as? Double, 10.5, format.title)
            XCTAssertEqual((p["{IPTC}"] as? [String: Any])?["City"] as? String, "Sampleville", format.title)
            XCTAssertEqual(p["Orientation"] as? Int ?? 1, 1, format.title)
            XCTAssertEqual([p["PixelWidth"] as? Int, p["PixelHeight"] as? Int], [48, 64], format.title)
            XCTAssertEqual([exif?["PixelXDimension"] as? Int, exif?["PixelYDimension"] as? Int], [48, 64], format.title)
        }
    }

    func testLocationIsRemovedEverywhere() throws {
        for format in OutputFormat.allCases {
            let data = try Converter.encode(input: src, format: format, keepLocation: false)
            let p = TestSupport.properties(of: data)
            XCTAssertNil(p["{GPS}"], format.title)
            XCTAssertNil((p["{IPTC}"] as? [String: Any])?["City"], format.title)
            XCTAssertEqual((p["{IPTC}"] as? [String: Any])?["Caption/Abstract"] as? String, "Caption", format.title)
            XCTAssertEqual(TestSupport.xmpPaths(of: data).filter(ImageMetadata.isLocation), [], format.title)
            XCTAssertNil(data.range(of: Data("Sampleville".utf8)), format.title)
            XCTAssertNotNil((p["{Exif}"] as? [String: Any])?["DateTimeOriginal"], format.title)
        }
    }

    /// HDR content must look the same after the pixels and the gain map are turned.
    func testGainMapIsTurnedWithPixels() throws {
        let area = CGRect(x: 0, y: 0, width: 256, height: 128)
        let space = CGColorSpace(name: CGColorSpace.displayP3)!
        let bright = CIColor(red: 3, green: 3, blue: 3, colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!)!
        let base = CIImage(color: .gray).cropped(to: area)
        let hdr = CIImage(color: bright).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64)).composited(over: base)
        let context = CIContext()
        for orientation in 1...8 {
            let photo = dir.appendingPathComponent("hdr\(orientation).heic")
            try context.writeHEIFRepresentation(of: base.settingProperties(["Orientation": orientation]), to: photo,
                                                format: .RGBA8, colorSpace: space, options: [.hdrImage: hdr])
            let expected = try brightCenter(try Data(contentsOf: photo), context)
            for format in [OutputFormat.heic, .jpeg] {
                let result = try brightCenter(try Converter.encode(input: photo, format: format, quality: 1), context)
                XCTAssertEqual(result.x, expected.x, accuracy: 3, "\(format) \(orientation)")
                XCTAssertEqual(result.y, expected.y, accuracy: 3, "\(format) \(orientation)")
            }
        }
    }

    func testPreviewIsLimitedAndUpright() throws {
        let data = try Converter.encode(input: src, format: .jpeg, maxPixelSize: 32)
        XCTAssertEqual(TestSupport.properties(of: data)["PixelHeight"] as? Int, 32)
        let thumbnail = try Converter.thumbnail(of: src, maxPixelSize: 32)
        XCTAssertEqual([thumbnail.width, thumbnail.height], [24, 32])
    }

    /// Center of the pixels brighter than SDR white.
    private func brightCenter(_ data: Data, _ context: CIContext) throws -> CGPoint {
        let image = try XCTUnwrap(CIImage(data: data, options: [.expandToHDR: true, .applyOrientationProperty: true]))
        let (width, height) = (Int(image.extent.width), Int(image.extent.height))
        var pixels = [Float](repeating: 0, count: width * height * 4)
        context.render(image, toBitmap: &pixels, rowBytes: width * 16, bounds: image.extent, format: .RGBAf,
                       colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        var (x, y, count) = (0, 0, 0)
        for i in 0..<(width * height) where pixels[i * 4] > 1.5 {
            x += i % width; y += i / width; count += 1
        }
        XCTAssertGreaterThan(count, 0, "no HDR pixels")
        return CGPoint(x: x / max(count, 1), y: y / max(count, 1))
    }
}
