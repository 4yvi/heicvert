import Foundation

/// Everything the app says about itself. `Scripts/make-app.sh` takes the name from here too.
enum AppInfo {
    static let name = "Heicvert"
    static let summary = "Converts HEIC photos to PNG, JPEG or smaller HEIC on your Mac."
    static let author = "Alexey Trofimov"
    static let site = URL(string: "https://4yvi.ru")!
    static let source = URL(string: "https://github.com/4yvi/heicvert")!
    static let issues = URL(string: "https://github.com/4yvi/heicvert/issues")!
}
