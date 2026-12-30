import Foundation

public enum ConverterError: Error, Equatable, Sendable, CustomStringConvertible {
    case fileNotFound(String)
    case notAnImage(String)
    case encodeFailed(String)
    case outputExists(String)
    case outputIsSource(String)
    case writeFailed(String)

    public var description: String {
        switch self {
        case .fileNotFound(let p): return "file not found: \(p)"
        case .notAnImage(let p): return "cannot read image: \(p)"
        case .encodeFailed(let p): return "cannot encode: \(p)"
        case .outputExists(let p): return "already exists: \(p)"
        case .outputIsSource(let p): return "the result would replace the original: \(p)"
        case .writeFailed(let p): return "cannot write: \(p)"
        }
    }
}
