import HEICConverterKit
import SwiftUI

struct SettingsPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 15) {
            Field("Convert to") {
                Choice("Convert to", [(.png, "PNG"), (.jpeg, "JPEG"), (.heic, "HEIC")], $model.preferences.format)
                Text(hint).font(.system(size: 12)).foregroundStyle(Theme.soft)
            }
            if model.preferences.format.supportsQuality { quality }
            Field("Save to") { DestinationMenu() }
            Field("If the file is already there") {
                Choice("If the file is already there", [(.ask, "Ask"), (.replace, "Replace"), (.keepBoth, "Keep both")],
                       $model.preferences.existing)
            }
            Toggle(isOn: $model.preferences.keepLocation) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep photo location")
                    Text("Date and camera are always kept").font(.system(size: 12)).foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(SwitchStyle())
            Spacer(minLength: 0)
            if !model.photos.isEmpty { SizeSummary(totals: model.sizes.totals) }
            action
        }
        .padding(16)
    }

    private var hint: String {
        switch model.preferences.format {
        case .png: "No quality loss, but much larger files"
        case .jpeg: "Opens everywhere"
        case .heic: "Smallest files, best for Apple devices"
        }
    }

    private var quality: some View {
        VStack(spacing: 7) {
            HStack {
                Text("Quality").foregroundStyle(Theme.dim)
                Spacer()
                Text("\(model.preferences.quality)%").fontWeight(.semibold).monospacedDigit()
            }
            .accessibilityHidden(true)
            QualitySlider(quality: Binding { model.preferences.quality } set: { model.preferences.quality = $0 })
        }
    }

    @ViewBuilder private var action: some View {
        if model.isRunning {
            Button { model.stop() } label: {
                Text(model.isStopping ? "Stopping…" : "Stop").font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(PanelButtonStyle(fill: Theme.wellFill, height: 40, isWide: true))
            .disabled(model.isStopping)
        } else {
            // The shortcut, Command-Return, belongs to the menu command.
            Button(model.convertTitle) { model.convert() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canConvert)
                .help("Convert (⌘↩)")
        }
    }
}

/// In steps of five, without the tick marks of a stepped slider.
struct QualitySlider: View {
    @Binding var quality: Int

    var body: some View {
        Slider(value: Binding { Double(quality) } set: { quality = Int(($0 / 5).rounded()) * 5 }, in: 10...100)
            .tint(Theme.selection)
            // Keeps its colour in a window that is not in front, like everything around it.
            .environment(\.controlActiveState, .key)
            // The arrows of a slider without steps could move it by less than five, which is nothing.
            .onKeyPress(.leftArrow) { step(-5) }
            .onKeyPress(.rightArrow) { step(5) }
            .accessibilityLabel("Quality")
            .accessibilityValue("\(quality)%")
    }

    private func step(_ change: Int) -> KeyPress.Result {
        quality = min(100, max(10, quality + change))
        return .handled
    }
}

private struct Field<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).foregroundStyle(Theme.dim)
            content
        }
    }
}

private struct Choice<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    init(_ title: String, _ options: [(value: Value, title: String)], _ selection: Binding<Value>) {
        self.title = title
        self.options = options
        _selection = selection
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(options, id: \.value) { option in
                Button(option.title) { selection = option.value }
                    .buttonStyle(ChoiceButtonStyle(isSelected: option.value == selection))
                    .accessibilityAddTraits(option.value == selection ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

private struct DestinationMenu: View {
    @Environment(AppModel.self) private var model

    private var destination: Preferences.Destination { model.preferences.destination }

    var body: some View {
        Menu {
            item("Next to the original", .nextToOriginal)
            item("Downloads", .downloads)
            if case .folder(let url) = destination { item(url.lastPathComponent, destination) }
            Divider()
            Button("Choose a folder…") { model.chooseFolder() }
        } label: {
            HStack {
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.soft)
            }
        }
        .menuStyle(.button)
        .buttonStyle(MenuFieldStyle())
        .menuIndicator(.hidden)
        .help(path)
        .accessibilityLabel("Save to")
        .accessibilityValue(title)
    }

    private var title: String {
        switch destination {
        case .nextToOriginal: "Next to the original"
        case .downloads: "Downloads"
        case .folder(let url): url.lastPathComponent
        }
    }

    private var path: String {
        if case .folder(let url) = destination { url.path } else { "" }
    }

    private func item(_ title: String, _ value: Preferences.Destination) -> some View {
        Toggle(title, isOn: Binding { destination == value } set: { _ in model.preferences.destination = value })
    }
}

/// The system switch turns grey in a window that is not in front, and "on" looks like "off".
private struct SwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? Theme.selection : .white.opacity(0.2))
                    .frame(width: 34, height: 20)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).padding(2)
                    }
                    .animation(.easeOut(duration: 0.12), value: configuration.isOn)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PictureButtonStyle())
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

private struct MenuFieldStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: 33)
            .background(Theme.wellFill, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Before and after, as numbers and as bars.
private struct SizeSummary: View {
    let totals: SizeBook.Totals

    var body: some View {
        let top = Double(max(totals.before, totals.after ?? 0, 1))
        VStack(spacing: 7) {
            row("Before", sizeText(totals.before))
            bar(Double(totals.before) / top, Color(red: 0.55, green: 0.57, blue: 0.60))
            if let after = totals.after {
                row("After", (totals.isExact ? "" : "about ") + sizeText(after))
                bar(Double(after) / top, Theme.selection)
            } else {
                row("After", "–").accessibilityValue("Not known yet")
                bar(1, Theme.wellFill)
            }
        }
        .padding(EdgeInsets(top: 12, leading: 13, bottom: 12, trailing: 13))
        .background(Theme.wellFill, in: .rect(cornerRadius: 14))
        .animation(.easeOut(duration: 0.2), value: totals)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.dim)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit().contentTransition(.identity)
        }
        .accessibilityElement(children: .combine)
    }

    private func bar(_ share: Double, _ color: Color) -> some View {
        GeometryReader { geometry in
            Capsule().fill(color).frame(width: max(5, geometry.size.width * share))
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}
