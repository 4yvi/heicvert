import Foundation
import CoreVideo
import ImageIO

/// The HDR gain map of the original, turned the same way as the pixels.
struct GainMap {
    let type: CFString
    let info: CFDictionary

    init?(source: CGImageSource, index: Int, orientation: Int) {
        // One map is enough: recent photos describe the same one in both ways.
        for type in [kCGImageAuxiliaryDataTypeISOGainMap, kCGImageAuxiliaryDataTypeHDRGainMap] {
            guard let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, index, type) as? [CFString: Any],
                  let turned = Self.upright(info, orientation: orientation) else { continue }
            self.type = type
            self.info = turned as CFDictionary
            return
        }
        return nil
    }

    private static func upright(_ info: [CFString: Any], orientation: Int) -> [CFString: Any]? {
        guard orientation != 1 else { return info }
        guard (2...8).contains(orientation),
              let data = info[kCGImageAuxiliaryDataInfoData] as? Data,
              var description = info[kCGImageAuxiliaryDataInfoDataDescription] as? [String: Any],
              let width = description["Width"] as? Int, let height = description["Height"] as? Int,
              let stride = description["BytesPerRow"] as? Int,
              (description["PixelFormat"] as? NSNumber)?.uint32Value == kCVPixelFormatType_OneComponent8,
              width > 0, height > 0, stride >= width, data.count >= stride * (height - 1) + width else { return nil }

        let swapsSides = orientation >= 5
        let (newWidth, newHeight) = swapsSides ? (height, width) : (width, height)
        var result = Data(count: newWidth * newHeight)
        result.withUnsafeMutableBytes { (target: UnsafeMutableRawBufferPointer) in
            data.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
                for y in 0..<newHeight {
                    for x in 0..<newWidth {
                        var (column, row) = swapsSides ? (y, x) : (x, y)
                        if [2, 3, 7, 8].contains(orientation) { column = width - 1 - column }
                        if [3, 4, 6, 7].contains(orientation) { row = height - 1 - row }
                        target[y * newWidth + x] = source[row * stride + column]
                    }
                }
            }
        }
        description["Width"] = newWidth
        description["Height"] = newHeight
        description["BytesPerRow"] = newWidth
        description["Orientation"] = nil
        var info = info
        info[kCGImageAuxiliaryDataInfoData] = result
        info[kCGImageAuxiliaryDataInfoDataDescription] = description
        return info
    }
}
