// A photo on an entry, wherever it is drawn (docs/ios/port/
// 12-screens-trackers.md §8.2; `src/hooks/useJournalPhotos.js#usePhotoUrl`): its
// owner's host is looked up, then the photo is read from there, and again once
// the connection is back.

import SwiftUI
import TrackerKit

/// How far a stored photo has got.
enum PhotoPhase {
    case loading, failed
    case shown(Image)
}

struct StoredPhoto<Content: View>: View {
    /// Whose entry it is on.
    let did: String
    let image: EntryImage
    @ViewBuilder let content: (PhotoPhase) -> Content
    @Environment(\.services) private var services
    @Environment(SyncStatus.self) private var sync
    @State private var address: Address = .asking

    private enum Address: Hashable {
        case asking, unknown
        case found(URL)
    }

    var body: some View {
        Group {
            switch address {
            case .asking: content(.loading)
            case .unknown: content(.failed)
            case .found(let url):
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let picture): content(.shown(picture))
                    case .failure: content(.failed)
                    default: content(.loading)
                    }
                }
                // One that failed is asked for again on the next connection.
                .id(sync.online)
            }
        }
        .task(id: Question(did: did, cid: image.image?.cid, online: sync.online)) {
            if case .found = address { return }
            address = await services?.images.resolveImageUrl(did: did, image: image).map(Address.found) ?? .unknown
        }
    }

    private struct Question: Hashable {
        var did: String
        var cid: String?
        var online: Bool
    }
}
