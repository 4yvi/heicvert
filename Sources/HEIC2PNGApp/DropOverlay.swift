import AppKit
import SwiftUI

/// Takes files dropped anywhere in the window.
struct PhotoDrop: DropDelegate {
    let model: AppModel

    /// `DropInfo` gives the files only after the drop, the pasteboard of the drag has them from the start.
    private var urls: [URL] {
        NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self],
                                              options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    func dropEntered(info: DropInfo) { model.offer = DropOffer(urls) }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: model.offer?.isEmpty == true ? .forbidden : .copy)
    }

    func dropExited(info: DropInfo) { model.offer = nil }

    func performDrop(info: DropInfo) -> Bool {
        model.offer = nil
        let urls = urls
        model.add(urls)
        return !urls.isEmpty
    }
}

struct DropOverlay: View {
    let offer: DropOffer

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: offer.isEmpty ? "nosign" : "arrow.down.to.line")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(offer.isEmpty ? Theme.dim : Theme.selection)
            Text(offer.title).font(.system(size: 24, weight: .semibold))
            Text(offer.detail).font(.system(size: 14)).foregroundStyle(Theme.soft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.08, blue: 0.094, opacity: 0.9), in: .rect(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20).strokeBorder(offer.isEmpty ? Theme.dim : Theme.selection, lineWidth: 2)
        }
        .padding(8)
        .allowsHitTesting(false)
    }
}
