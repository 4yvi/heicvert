import CoreGraphics
import Foundation
import HEICConverterKit
import ImageIO

/// Invented photos in a frozen state, for screenshots: `--demo problems`.
@MainActor
struct Demo {
    enum State: String {
        case empty, photos, drag, progress, problems, again, preview, many
    }

    private(set) var preferences = Preferences()
    private(set) var photos: [Photo] = []
    private(set) var sizes = SizeBook()
    private(set) var offer: DropOffer?
    let opensFirst: Bool
    private let pictures: [CGImage]

    nonisolated static var isRequested: Bool { CommandLine.arguments.contains("--demo") }

    static func fromArguments(_ arguments: [String] = CommandLine.arguments) -> Demo? {
        guard let index = arguments.firstIndex(of: "--demo") else { return nil }
        return Demo(arguments.dropFirst(index + 1).first.flatMap(State.init) ?? .photos)
    }

    init(_ state: State) {
        pictures = Scene.all.compactMap { $0.draw() }
        opensFirst = state == .preview
        if state == .preview { preferences.quality = 30 }
        if state == .many { preferences.showsList = true }
        if state == .drag { offer = DropOffer(photos: 12, others: 2) }
        guard state != .empty else { return }

        let settings = preferences.conversion
        let megabytes = [2.4, 3.1, 1.8, 2.9, 2.2, 3.6, 2.7, 1.9, 3.3]
        for index in 0..<(state == .many ? 48 : 5) {
            let folder = URL(filePath: "/Demo", directoryHint: .isDirectory)
            let url = folder.appending(path: "IMG_\(4021 + index).HEIC")
            let bytes = megabytes[index % megabytes.count] * 1e6
            var photo = Photo(url: url, bytes: Int(bytes))
            for format in OutputFormat.allCases {
                for quality in 10...100 {
                    let share = Double(quality) / 100
                    let settings = ConversionSettings(format: format, quality: share)
                    sizes[url, Encoding(settings)] = Int(bytes * Self.ratio(format, quality: share))
                }
            }
            photo.state = Self.photoState(state, index, url)
            if photo.state == .done {
                photo.result = .init(output: folder.appending(path: "IMG_\(4021 + index).jpg"),
                                     bytes: sizes[url, Encoding(settings)] ?? 0, settings: settings)
            }
            photos.append(photo)
        }
        if state == .again { preferences.format = .png }
    }

    /// How large a result is next to its photo.
    private static func ratio(_ format: OutputFormat, quality: Double) -> Double {
        switch format {
        case .png: 5.2
        case .jpeg: 0.25 + 1.6 * pow(quality, 3)
        case .heic: quality * quality
        }
    }

    private static func photoState(_ state: State, _ index: Int, _ url: URL) -> Photo.State {
        switch (state, index) {
        case (.progress, 0...1), (.again, _), (.many, 0..<3), (.many, 4..<7): .done
        case (.progress, 2), (.many, 7): .running
        case (.progress, _), (.many, 8...): .queued
        case (.problems, 1), (.many, 3): .exists
        case (.problems, 3): .failed(.notAnImage(url.path))
        case (.problems, _): .done
        default: .waiting
        }
    }

    func picture(of photo: Photo) -> CGImage? {
        photos.firstIndex { $0.id == photo.id }.map { pictures[$0 % pictures.count] }
    }

    func result(of photo: Photo, _ settings: ConversionSettings) -> CGImage? {
        guard let picture = picture(of: photo) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, settings.format.utType.identifier as CFString, 1, nil) else { return nil }
        let quality = [kCGImageDestinationLossyCompressionQuality: settings.quality] as CFDictionary
        CGImageDestinationAddImage(destination, picture, settings.format.supportsQuality ? quality : nil)
        return CGImageDestinationFinalize(destination) ? decodeImage(data as Data) : nil
    }
}

/// A sun over two rows of hills, on a canvas of 120 by 90.
private struct Scene {
    let top: UInt32, bottom: UInt32, far: UInt32, near: UInt32, sun: UInt32
    let sunX: CGFloat

    static let all = [
        Scene(top: 0xffb36b, bottom: 0xd9577a, far: 0x5b2a5e, near: 0x33173f, sun: 0xffe9b8, sunX: 30),
        Scene(top: 0x8fd3f4, bottom: 0xd8f0f7, far: 0x3c7a6b, near: 0x1f4a45, sun: 0xfff7d6, sunX: 41),
        Scene(top: 0x27315f, bottom: 0x7c5fa8, far: 0x1b2145, near: 0x0d1129, sun: 0xf4f1ff, sunX: 52),
        Scene(top: 0xf7c9a9, bottom: 0xf2e3cf, far: 0xb0663f, near: 0x74391f, sun: 0xffffff, sunX: 63),
        Scene(top: 0x4aa3df, bottom: 0xa9dcf5, far: 0xe0c287, near: 0xb58f4e, sun: 0xfffbe0, sunX: 74),
        Scene(top: 0xa8c686, bottom: 0xe9f0c9, far: 0x4c7a3a, near: 0x28491f, sun: 0xfffde8, sunX: 85)
    ]

    func draw() -> CGImage? {
        let scale: CGFloat = 14
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(120 * scale), height: Int(90 * scale), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // From the top, as in the drawing.
        context.translateBy(x: 0, y: 90 * scale)
        context.scaleBy(x: scale, y: -scale)

        func color(_ hex: UInt32) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                    blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        }
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        /// A smooth line through the points; only the first bend is given, the rest mirror it.
        func hills(from start: CGPoint, bend: CGPoint, through points: [CGPoint], _ hex: UInt32) {
            var (control, last) = (bend, start)
            context.move(to: start)
            for (index, next) in points.enumerated() {
                if index > 0 { control = point(2 * last.x - control.x, 2 * last.y - control.y) }
                context.addQuadCurve(to: next, control: control)
                last = next
            }
            context.addLine(to: point(120, 90))
            context.addLine(to: point(0, 90))
            context.closePath()
            context.setFillColor(color(hex))
            context.fillPath()
        }

        guard let sky = CGGradient(colorsSpace: space, colors: [color(top), color(bottom)] as CFArray, locations: nil)
        else { return nil }
        context.drawLinearGradient(sky, start: point(0, 0), end: point(0, 90), options: [])
        context.setFillColor(color(sun))
        context.fillEllipse(in: CGRect(x: sunX - 9, y: 19, width: 18, height: 18))
        hills(from: point(0, 62), bend: point(18, 40),
              through: [point(34, 52), point(66, 46), point(96, 40), point(120, 54)], far)
        hills(from: point(0, 76), bend: point(30, 58), through: [point(58, 72), point(120, 66)], near)
        return context.makeImage()
    }
}
