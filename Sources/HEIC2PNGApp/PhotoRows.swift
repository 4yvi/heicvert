import SwiftUI

/// The compact view for large folders.
struct PhotoRows: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.photos) { photo in
                    PhotoRow(photo: photo, sizes: model.sizeLine(for: photo))
                }
            }
        }
        .background(Theme.panelFill)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }
}

private struct PhotoRow: View {
    @Environment(AppModel.self) private var model
    let photo: Photo
    let sizes: String
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Button { model.opened = photo.id } label: {
                HStack(spacing: 12) {
                    Color.clear
                        .overlay { PhotoPicture(photo: photo, side: 128) }
                        .frame(width: 46, height: 34)
                        .clipShape(.rect(cornerRadius: 7))
                    Text(photo.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(sizes).foregroundStyle(Theme.dim).monospacedDigit().lineLimit(1)
                        .frame(width: 170, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PictureButtonStyle())
            .disabled(photo.hasFailed)
            .help(photo.name)
            .accessibilityHint("Compare before and after")
            HStack(spacing: 6) { status }
                .frame(width: 178, alignment: .trailing)
            Button("Remove from the list", systemImage: "xmark") { model.remove(photo) }
                .buttonStyle(RoundButtonStyle(fill: Theme.wellFill))
                .help("Remove from the list")
                .foregroundStyle(isHovered ? Color.white : Theme.dim)
                .disabled(photo.state == .running)
        }
        .padding(.horizontal, 12)
        .frame(height: 57)
        .background(.white.opacity(isHovered ? 0.04 : 0))
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 1) }
        .onHover { isHovered = $0 }
    }

    @ViewBuilder private var status: some View {
        switch photo.state {
        case .waiting, .queued:
            Text("Waiting").foregroundStyle(Theme.dim)
        case .running:
            RunningBar(track: Theme.wellFill).frame(width: 60)
        case .done:
            Label("Done", systemImage: "checkmark")
                .labelIconToTitleSpacing(5)
                .foregroundStyle(Theme.done)
            Button("Show") { model.show(photo) }.buttonStyle(.well).help("Show in Finder")
        case .exists:
            Button("Replace") { model.convert(photo, answer: .replace) }.buttonStyle(.well)
            Button("Keep both") { model.convert(photo, answer: .keepBoth) }.buttonStyle(.well)
        case .failed(let error):
            Text(photo.hasUnsavedResult ? "Cannot save" : error == .notAnImage(photo.url.path) ? "Cannot read" : "Failed")
                .foregroundStyle(Theme.failure)
                .help(error.shortText)
                .accessibilityLabel(error.shortText)
            Button("Try again") { model.convert(photo) }.buttonStyle(.well)
        }
    }
}
