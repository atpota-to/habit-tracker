// The Bluesky composer (docs/ios/port/11-screens-home-checkin.md §2.9). Not
// built yet: this stands in its place in the frame until its builder replaces
// the file.

import SwiftUI
import TrackerKit

struct ComposerSheet: View {
    let payload: SharePayload
    let close: () -> Void

    var body: some View {
        SheetPlaceholder(title: "Post to Bluesky", close: close)
    }
}
