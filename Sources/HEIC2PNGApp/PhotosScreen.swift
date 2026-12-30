import SwiftUI

struct PhotosScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            PhotosHeader()
            ZStack {
                if model.photos.isEmpty {
                    EmptyScreen()
                } else {
                    // Stays below the comparison, so that the scroll position is kept.
                    Group {
                        if model.preferences.showsList { PhotoRows() } else { PhotoCards() }
                    }
                    .opacity(model.opened == nil ? 1 : 0)
                    .disabled(model.opened != nil)
                    .accessibilityHidden(model.opened != nil)
                    if let photo = model.openedPhoto { CompareView(photo: photo) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if let toast = model.toast {
                    ToastView(toast: toast)
                        .padding(.bottom, 16)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: model.toast)
        }
    }
}

private struct PhotosHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 7) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.title).font(.system(size: 22, weight: .semibold)).monospacedDigit()
                    .accessibilityAddTraits(.isHeader)
                Text(model.trouble ?? model.subtitle)
                    .foregroundStyle(model.trouble == nil ? Theme.soft : Theme.question)
            }
            .lineLimit(1)
            // Clicks on the labels go to the `TitleBarArea` below.
            .allowsHitTesting(false)
            Spacer(minLength: 12)
            if !model.photos.isEmpty {
                view("Cards", "square.grid.2x2", isList: false)
                view("List", "list.bullet", isList: true)
                Button("Clear") { model.clear() }
                Button { model.choosePhotos() } label: { Label("Add photos…", systemImage: "plus") }
                    .fixedSize()
            }
        }
        .buttonStyle(.panel)
        .frame(height: 44)
    }

    private func view(_ title: String, _ symbol: String, isList: Bool) -> some View {
        let isSelected = model.preferences.showsList == isList
        return Button(title, systemImage: symbol) {
            model.preferences.showsList = isList
            model.opened = nil
        }
        .labelStyle(.iconOnly)
        .buttonStyle(PanelButtonStyle(padding: 0))
        .foregroundStyle(isSelected ? Theme.selection : Theme.soft)
        .help(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct EmptyScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 132, height: 132)
                .accessibilityHidden(true)
            Text("Drop HEIC photos or a folder").font(.system(size: 21, weight: .semibold))
            Text("Your originals stay as they are. Nothing leaves this Mac.")
                .font(.system(size: 14)).foregroundStyle(Theme.dim)
            Button { model.choosePhotos() } label: { Label("Choose photos…", systemImage: "plus") }
                .buttonStyle(PanelButtonStyle(fill: Theme.wellFill, height: 36))
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.panelFill, in: .rect(cornerRadius: Theme.panelRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.panelRadius)
                .strokeBorder(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
    }
}

private struct ToastView: View {
    @Environment(AppModel.self) private var model
    let toast: AppModel.Toast

    var body: some View {
        HStack(spacing: 12) {
            Text(toast.text).lineLimit(1).truncationMode(.middle)
            if toast.canUndo {
                Button("Undo") { model.undo() }.buttonStyle(.well).fixedSize()
            }
        }
        .padding(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: toast.canUndo ? 8 : 16))
        .frame(minHeight: 42)
        .background(Color(red: 0.114, green: 0.125, blue: 0.141), in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.16)) }
        .padding(.horizontal, 16)
    }
}
