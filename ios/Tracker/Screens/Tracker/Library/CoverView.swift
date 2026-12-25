// A book's cover or a film's poster (docs/ios/port/14-books-and-films.md §6.6;
// `src/screens/library/Cover.jsx`): small, on the tracker's tint, with the
// kind's own glyph where there is no picture. The title beside it names the
// work, so VoiceOver skips it.

import SwiftUI
import TrackerKit

struct CoverView: View {
    /// Whose record the picture is in.
    var did = ""
    /// The record's own picture: a book's `cover`, a film's `poster`.
    var blob: JSONValue?
    /// An address on the web: the catalogue's, or one a record names.
    var url: String?
    let kind: GlyphName

    /// Where the record's picture is, once its owner's host is found.
    @State private var found: (picture: Picture, url: URL?)?
    /// The address that didn't load, so it isn't asked for again.
    @State private var failed: URL?
    @Environment(\.services) private var services
    @Environment(\.trackerLabel) private var label

    private struct Picture: Hashable {
        let did, cid: String
    }

    var body: some View {
        let shape = RoundedRectangle.rounded(6)
        label.palette.tint
            .overlay { picture }
            .frame(width: 36, height: 54)
            .clipShape(shape)
            // The web's `--shadow-hairline`: a line under it, round its corners.
            .background { shape.fill(Palette.rule).offset(y: 1) }
            .accessibilityHidden(true)
            .task(id: own) {
                guard let own, own != found?.picture, let blob = blob?.objectValue else { return }
                var image = EntryImage(raw: [:])
                image.image = BlobRef(raw: blob)
                let url = await services?.images.resolveImageUrl(did: own.did, image: image)
                if !Task.isCancelled { found = (own, url) }
            }
    }

    @ViewBuilder private var picture: some View {
        let request = request
        if let request, request.url != failed {
            RemoteImage(request, side: 54) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill().accessibilityIgnoresInvertColors()
                case .failure: Color.clear.onAppear { failed = request.url }
                default: Color.clear
                }
            }
        } else {
            ConceptIconView(ConceptIcon(kind), size: 18, scales: false).foregroundStyle(label.palette.mark)
        }
    }

    private var own: Picture? {
        guard !did.isEmpty, let cid = blob?.objectValue.flatMap({ BlobRef(raw: $0).cid }), !cid.isEmpty else { return nil }
        return Picture(did: did, cid: cid)
    }

    private var request: URLRequest? {
        // What a blob's address holds never changes; another's may.
        if let own, own == found?.picture, let kept = found?.url { return URLRequest(url: kept, cachePolicy: .returnCacheDataElseLoad) }
        return url.flatMap { $0.isEmpty ? nil : URL(string: $0) }.map { URLRequest(url: $0) }
    }
}

extension CoverView {
    /// The picture a record of yours holds.
    init(record uri: String, blob: JSONValue?, url: String? = nil, kind: GlyphName) {
        self.init(did: Units.didOfUri(uri) ?? "", blob: blob, url: url, kind: kind)
    }
}

#Preview("CoverView") {
    HStack(spacing: Space.s4) {
        CoverView(kind: .book)
        CoverView(kind: .film).trackerLabel(.plum)
    }
    .trackerLabel(.moss)
    .padding()
    .background(Palette.page)
}
