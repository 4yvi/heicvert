import HEICConverterKit
import SwiftUI

struct PhotoCards: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 226), spacing: 12)], spacing: 12) {
                ForEach(model.photos) { photo in
                    PhotoCard(photo: photo, sizes: model.sizeLine(for: photo))
                }
                AddCard()
            }
        }
        .scrollIndicators(.automatic)
        .clipShape(.rect(cornerRadius: Theme.cardRadius))
    }
}

private struct PhotoCard: View {
    @Environment(AppModel.self) private var model
    let photo: Photo
    let sizes: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            picture
            Text(photo.name).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 5)
                .help(photo.name)
            HStack(spacing: 6) { details }
                .frame(height: 30)
                .padding(EdgeInsets(top: 0, leading: 5, bottom: 3, trailing: 5))
        }
        .padding(9)
        .background(Theme.panelFill, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay { RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(edge) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(photo.name)
    }

    private var picture: some View {
        Button { model.opened = photo.id } label: {
            Color.clear
                .overlay { PhotoPicture(photo: photo, side: 640) }
                .overlay { Color.black.opacity(isDimmed ? 0.28 : 0) }
                .frame(height: 128)
                .clipShape(.rect(cornerRadius: 12))
                .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(PictureButtonStyle())
        .disabled(photo.hasFailed)
        .help(tooltip)
        .accessibilityLabel("Compare before and after")
        .overlay(alignment: .topLeading) {
            if photo.state == .done {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.06))
                    .frame(width: 24, height: 24)
                    .background(Theme.done, in: .circle)
                    .padding(8)
                    .accessibilityLabel("Converted")
            }
        }
        .overlay(alignment: .topTrailing) {
            if photo.state != .running {
                Button("Remove from the list", systemImage: "xmark") { model.remove(photo) }
                    .buttonStyle(RoundButtonStyle())
                    .help("Remove from the list")
                    .padding(7)
            }
        }
        .overlay(alignment: .bottomLeading) {
            switch photo.state {
            case .running: RunningBar().padding(10)
            case .exists: badge("Already in this folder", Theme.question)
            case .failed(let error): badge(error.shortText, Theme.failure)
            default: EmptyView()
            }
        }
    }

    private var tooltip: String {
        // The badge cuts long folder names.
        if case .failed(let error) = photo.state { error.shortText } else { "Compare before and after" }
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .lineLimit(1)
            .labelIconToTitleSpacing(6)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Theme.badgeFill, in: .capsule)
            .padding(8)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var details: some View {
        switch photo.state {
        case .exists:
            Button("Replace") { model.convert(photo, answer: .replace) }.buttonStyle(.wideWell)
            Button("Keep both") { model.convert(photo, answer: .keepBoth) }.buttonStyle(.wideWell)
        case .failed:
            Button("Try again") { model.convert(photo) }.buttonStyle(.wideWell)
            Button("Remove") { model.remove(photo) }.buttonStyle(.wideWell)
        default:
            Text(sizes).foregroundStyle(Theme.dim).monospacedDigit().lineLimit(1)
            Spacer(minLength: 0)
            if photo.state == .done {
                Button("Show") { model.show(photo) }.buttonStyle(.well).help("Show in Finder")
            }
        }
    }

    private var isDimmed: Bool { photo.state == .waiting || photo.state == .queued || photo.hasFailed }

    private var edge: Color {
        switch photo.state {
        case .running: Theme.selection.opacity(0.7)
        case .exists: Theme.question.opacity(0.7)
        case .failed: Theme.failure.opacity(0.7)
        default: .clear
        }
    }
}

extension ConverterError {
    var shortText: String {
        switch self {
        case .notAnImage: "Cannot read this file"
        case .fileNotFound: "The file is gone"
        case .encodeFailed: "Cannot convert this photo"
        case .outputExists(let path), .outputIsSource(let path), .writeFailed(let path):
            "Cannot save to \(URL(filePath: path).deletingLastPathComponent().lastPathComponent)"
        }
    }
}

private struct AddCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.choosePhotos() } label: {
            VStack(spacing: 9) {
                Image(systemName: "plus").font(.system(size: 17, weight: .regular))
                Text("Add photos\nor drop them anywhere").multilineTextAlignment(.center)
            }
            .foregroundStyle(Color(red: 0.87, green: 0.89, blue: 0.91))
            .frame(maxWidth: .infinity, minHeight: 215, maxHeight: .infinity)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius)
                    .strokeBorder(.white.opacity(0.34), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .contentShape(.rect(cornerRadius: Theme.cardRadius))
        }
        .buttonStyle(.plain)
    }
}

/// The photo cropped to the place it is given.
struct PhotoPicture: View {
    @Environment(AppModel.self) private var model
    let photo: Photo
    /// Longest side in pixels.
    let side: Int
    @State private var image: CGImage?

    private struct Request: Equatable {
        let id: Photo.ID
        let side: Int
        /// "Try again" reads the file again.
        let hasFailed: Bool
    }

    var body: some View {
        ZStack {
            if let image = image ?? model.cachedThumbnail(photo, side: side) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Rectangle().fill(Theme.wellFill)
                Image(systemName: "photo").foregroundStyle(Theme.dim).accessibilityHidden(true)
            }
        }
        .task(id: Request(id: photo.id, side: side, hasFailed: photo.hasFailed)) {
            if let loaded = await model.thumbnail(photo, side: side) { image = loaded }
        }
    }
}

/// ImageIO does not tell how far a file is, so the bar only shows that work goes on.
struct RunningBar: View {
    var track = Theme.badgeFill.opacity(0.7)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if reduceMotion {
                Capsule().fill(Theme.selection.opacity(0.8))
            } else {
                TimelineView(.animation(paused: model.demo != nil)) { context in
                    let phase = model.demo == nil
                        ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4 : 0.45
                    GeometryReader { geometry in
                        let length = geometry.size.width * 0.38
                        Capsule().fill(Theme.selection)
                            .frame(width: length)
                            .offset(x: -length + (geometry.size.width + length) * phase)
                    }
                }
            }
        }
        .background(track)
        .clipShape(.capsule)
        .frame(height: 5)
        .accessibilityElement()
        .accessibilityLabel("Converting")
    }
}
