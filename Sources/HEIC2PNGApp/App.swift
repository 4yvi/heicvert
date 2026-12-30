import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(demo: Demo.fromArguments())

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    /// "Open With" in Finder and files dropped on the icon.
    func application(_ application: NSApplication, open urls: [URL]) { model.add(urls) }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct HEICApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    private var model: AppModel { delegate.model }

    init() {
        // Otherwise AppKit takes `--demo problems` for files to open.
        UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
        // Nor does a demo that was killed ask next time whether to reopen its windows.
        if Demo.isRequested { UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true]) }
    }

    var body: some Scene {
        // The place of the window is remembered by its id; a demo has its own.
        Window(AppInfo.name, id: Demo.isRequested ? "demo" : "main") {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .frame(minWidth: 860, minHeight: 600)
        }
        .defaultSize(width: 1060, height: 690)
        .windowStyle(.hiddenTitleBar)
        .restorationBehavior(Demo.isRequested ? .disabled : .automatic)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About \(AppInfo.name)") { AboutWindow.show() }
            }
            CommandGroup(replacing: .newItem) {
                Button("Add Photos…") { model.choosePhotos() }
                    .keyboardShortcut("o")
                Button("Convert") { model.convert() }
                    .keyboardShortcut(.return)
                    .disabled(!model.canConvert)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }
                    .keyboardShortcut("z")
                    .disabled(!model.canUndo)
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            SettingsPanel()
                .frame(width: 262)
                // A plain fill: tinted system glass changes its colour when the window loses focus.
                .background(Theme.sidebarFill, in: .rect(cornerRadius: Theme.panelRadius))
                .overlay { RoundedRectangle(cornerRadius: Theme.panelRadius).strokeBorder(.white.opacity(0.08)) }
                .padding(EdgeInsets(top: 54, leading: 12, bottom: 12, trailing: 0))
            PhotosScreen()
                .padding(EdgeInsets(top: 14, leading: 16, bottom: 12, trailing: 16))
        }
        .font(.system(size: 13))
        .overlay {
            if let offer = model.offer { DropOverlay(offer: offer) }
        }
        // Before the safe area is left, so that the title bar takes files too.
        .onDrop(of: [.fileURL], delegate: PhotoDrop(model: model))
        .ignoresSafeArea(.container, edges: .top)
        .background(alignment: .top) { TitleBarArea().frame(height: TitleBarArea.height).ignoresSafeArea() }
        // Laid past the edges, so that the window's own rounding cuts the corners.
        .background(WindowBackdrop().padding(-40).ignoresSafeArea())
    }
}
