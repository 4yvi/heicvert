import Foundation
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Identifiable, Sendable {
    case png, jpeg, heic

    public var id: String { rawValue }

    public var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        }
    }

    public var fileExtension: String { self == .jpeg ? "jpg" : rawValue }

    /// PNG is lossless and has no quality setting.
    public var supportsQuality: Bool { self != .png }

    public var title: String { rawValue.uppercased() }
}
