import Foundation
import HEICConverterKit

let usage = """
Usage: heic2png <file|folder>... [options]
Converts HEIC photos to PNG, JPEG or HEIC. The originals are never changed.

  -f, --format <fmt>     output format: png (default), jpeg, heic
  -q, --quality <1-100>  quality for jpeg and heic (default 90; png is lossless)
  -o, --output <folder>  where to save results (default: next to the originals)
  -r, --recursive        look inside subfolders
      --overwrite        replace existing results
      --keep-both        save under a new name if the result already exists
      --no-location      leave out GPS coordinates and place names
  -h, --help             show this help
"""

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func fail(_ message: String) -> Never {
    printError(message + "\n" + usage)
    exit(2)
}

var inputs: [URL] = []
var settings = ConversionSettings()
var recursive = false
var overwrite = false
var keepBoth = false

var args = Array(CommandLine.arguments.dropFirst())[...]
while let a = args.popFirst() {
    switch a {
    case "-h", "--help": print(usage); exit(0)
    case "-r", "--recursive": recursive = true
    case "--overwrite": overwrite = true
    case "--keep-both": keepBoth = true
    case "--no-location": settings.keepLocation = false
    case "-f", "--format":
        guard let v = args.popFirst(), let f = OutputFormat(rawValue: v.lowercased() == "jpg" ? "jpeg" : v.lowercased())
        else { fail("invalid format (use png, jpeg or heic)") }
        settings.format = f
    case "-q", "--quality":
        guard let v = args.popFirst(), let q = Int(v), (1...100).contains(q) else { fail("quality must be from 1 to 100") }
        settings.quality = Double(q) / 100
    case "-o", "--output":
        guard let v = args.popFirst() else { fail("missing output folder") }
        settings.outputDir = URL(fileURLWithPath: v)
    default:
        if a.hasPrefix("-") { fail("unknown option \(a)") }
        inputs.append(URL(fileURLWithPath: a))
    }
}
if inputs.isEmpty { fail("no files given") }
if overwrite && keepBoth { fail("--overwrite and --keep-both cannot be used together") }
settings.existing = overwrite ? .replace : keepBoth ? .keepBoth : .ask

let queue = ConversionQueue()
var remaining = await queue.add(inputs, settings: settings, recursive: recursive).count
if remaining == 0 { print("No HEIC files found"); exit(1) }

var failures = 0
for await item in queue.updates where item.isSettled {
    let name = item.input.lastPathComponent
    switch item.state {
    case .done(let output, _, _):
        print("✓ \(name) → \(output.path)")
    case .exists(let output):
        failures += 1
        printError("✗ \(name): \(ConverterError.outputExists(output.path))")
    case .failed(let error):
        failures += 1
        printError("✗ \(name): \(error)")
    case .waiting, .running, .cancelled: break
    }
    remaining -= 1
    if remaining == 0 { break }
}
exit(failures == 0 ? 0 : 1)
