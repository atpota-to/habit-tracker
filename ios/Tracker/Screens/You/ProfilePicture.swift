// Where your own picture or banner is (`src/hooks/useAvatarUrl.js`): the app
// profile's are blobs on your own server, whose address has to be looked up.

import SwiftUI
import TrackerKit

extension View {
    /// Follows one of your saved pictures. `url` is nil without one, and until
    /// its address is known.
    func resolvesPicture(_ blob: BlobRef?, to url: Binding<URL?>) -> some View {
        modifier(PictureAddress(blob: blob, url: url))
    }
}

private struct PictureAddress: ViewModifier {
    let blob: BlobRef?
    @Binding var url: URL?
    @Environment(TrackerStore.self) private var store
    @Environment(\.services) private var services

    private struct Key: Equatable { var did: String?, cid: String? }

    func body(content: Content) -> some View {
        content.task(id: Key(did: store.did, cid: blob?.cid)) {
            guard let blob, let did = store.did, let services else {
                url = nil
                return
            }
            var image = EntryImage()
            image.image = blob
            let found = await services.images.resolveImageUrl(did: did, image: image)
            if !Task.isCancelled { url = found }
        }
    }
}
