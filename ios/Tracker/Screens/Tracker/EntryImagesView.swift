// The photos on a journal's or a form's entry (docs/ios/port/
// 12-screens-trackers.md §7.7; `src/screens/tracker/EntryImages.jsx`): each is
// read from its owner's PDS, and its words stand in while it loads, offline, or
// when it can't be shown.

import SwiftUI
import TrackerKit

struct EntryImagesView: View {
    /// Whose entry it is.
    let did: String
    let images: [EntryImage]

    var body: some View {
        if !images.isEmpty {
            FlowLayout(spacing: Space.s2) {
                ForEach(Array(images.enumerated()), id: \.offset) { _, image in EntryPhoto(did: did, image: image) }
            }
            .padding(.top, Space.s2)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: images.count == 1 ? "Photo" : "\(images.count) photos"))
        }
    }
}

private struct EntryPhoto: View {
    let did: String
    let image: EntryImage
    @Environment(\.services) private var services
    @Environment(SyncStatus.self) private var sync
    @State private var url: URL?

    private static let side: CGFloat = 88

    var body: some View {
        RemoteImage(url.map { URLRequest(url: $0) }, side: Self.side) { phase in
            if let picture = phase.image {
                picture.resizable().scaledToFill().accessibilityIgnoresInvertColors()
                    .accessibilityLabel(Text(verbatim: alt))
                    .accessibilityHidden(alt.isEmpty)
            } else {
                Text(verbatim: alt.isEmpty ? "A photo" : alt).type(.micro, weight: .regular)
                    .foregroundStyle(Palette.dim)
                    .multilineTextAlignment(.center)
                    .padding(Space.s1)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .background(Palette.sunken)
        .clipShape(.rounded(Radius.segment))
        // Again once the connection is back.
        .task(id: Question(did: did, cid: image.image?.cid, online: sync.online)) {
            if url == nil { url = await services?.images.resolveImageUrl(did: did, image: image) }
        }
    }

    private var alt: String { image.alt ?? "" }

    private struct Question: Hashable {
        var did: String
        var cid: String?
        var online: Bool
    }
}
