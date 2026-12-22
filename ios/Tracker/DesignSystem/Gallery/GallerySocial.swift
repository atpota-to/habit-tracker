// The gallery's "Friends and You" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/23-Social.jsx`: examples of the primitives in
// `DesignSystem/Social/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GallerySocial: View {
    var body: some View {
        GalleryUnfilled(
            section: .social, web: "23-Social.jsx",
            primitives: [
                "FeedCard", "FeedReplies", "Standings", "LevelCard",
            ])
    }
}
#endif
