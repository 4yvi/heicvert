import HEICConverterKit
import SwiftUI

/// One photo at a time; the arrow keys move between them.
struct CompareView: View {
    @Environment(AppModel.self) private var model
    let photo: Photo
    @FocusState private var isFocused: Bool

    var body: some View {
        // The stack stays when the photo changes, and so does the focus.
        ZStack { Comparison(photo: photo).id(photo.id) }
            // Keys come here only while no other control, such as the quality slider, has the focus.
            .focusable()
            .focusEffectDisabled()
            .focused($isFocused)
            .onKeyPress(.leftArrow) { step(-1) }
            .onKeyPress(.rightArrow) { step(1) }
            .onAppear { isFocused = true }
            .simultaneousGesture(TapGesture().onEnded { isFocused = true })
    }

    private func step(_ offset: Int) -> KeyPress.Result {
        model.step(by: offset)
        return .handled
    }
}

/// The original on the left of the divider, the result with the current settings on the right.
private struct Comparison: View {
    private static let side = 2000

    @Environment(AppModel.self) private var model
    let photo: Photo
    @State private var before: CGImage?
    @State private var after: CGImage?
    @State private var isWorking = true
    @State private var split = 0.5

    private var encoding: Encoding { Encoding(model.preferences.conversion) }

    var body: some View {
        VStack(spacing: 0) {
            bar
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.3)
                    picture(before ?? model.cachedThumbnail(photo, side: 640))
                    picture(after).mask(alignment: .trailing) {
                        Rectangle().frame(width: geometry.size.width * (1 - split))
                    }
                    divider.position(x: geometry.size.width * split, y: geometry.size.height / 2)
                    HStack {
                        label("HEIC, \(sizeText(photo.bytes))", isBusy: false)
                        Spacer()
                        label([model.preferences.format.title, model.sizeAfter(photo)].compactMap(\.self)
                            .joined(separator: ", "), isBusy: isWorking)
                    }
                    .padding(14)
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    split = min(0.98, max(0.02, value.location.x / geometry.size.width))
                })
            }
            .clipped()
            .pointerStyle(.columnResize)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Before and after divider")
            .accessibilityValue("\(Int(split * 100))%")
            .accessibilityAdjustableAction { direction in
                split = min(0.98, max(0.02, split + (direction == .increment ? 0.1 : -0.1)))
            }
        }
        .background(Theme.panelFill)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
        .task { before = await model.thumbnail(photo, side: Self.side) }
        .task(id: encoding) { await update() }
    }

    private func update() async {
        isWorking = true
        if after != nil {   // the slider may still be moving
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
        }
        let image = await model.result(photo, side: Self.side)
        guard !Task.isCancelled else { return }
        after = image
        await model.measureOpened(photo)
        if !Task.isCancelled { isWorking = false }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            Button("Previous photo", systemImage: "chevron.left") { model.step(by: -1) }
                .buttonStyle(RoundButtonStyle(fill: Theme.wellFill))
                .help("Previous photo (←)")
            Button("Next photo", systemImage: "chevron.right") { model.step(by: 1) }
                .buttonStyle(RoundButtonStyle(fill: Theme.wellFill))
                .help("Next photo (→)")
            Text(photo.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .padding(.leading, 4)
            Spacer()
            Button("Close") { model.opened = nil }
                .buttonStyle(PanelButtonStyle(fill: Theme.wellFill, height: 30))
                .keyboardShortcut(.cancelAction)
                .help("Close (Esc)")
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
    }

    @ViewBuilder private func picture(_ image: CGImage?) -> some View {
        if let image {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var divider: some View {
        ZStack {
            Rectangle().fill(.white).frame(width: 2)
            Image(systemName: "chevron.left.chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.panelFill)
                .frame(width: 38, height: 38)
                .background(.white, in: .circle)
        }
        .frame(width: 38)
    }

    private func label(_ text: String, isBusy: Bool) -> some View {
        HStack(spacing: 7) {
            if isBusy { ProgressView().controlSize(.mini) }
            Text(text).fontWeight(.semibold).monospacedDigit()
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Theme.badgeFill, in: .capsule)
    }
}
