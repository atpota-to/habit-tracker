// The gallery's "Lists and headers" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/13-Lists.jsx`: examples of the primitives in
// `DesignSystem/Lists/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryLists: View {
    var body: some View {
        GalleryUnfilled(
            section: .lists, web: "13-Lists.jsx",
            primitives: [
                "ListRow", "RowIcon", "SectionBlock", "PageHeader", "SolidHero", "BackLink", "Avatar", "Chip",
                "EmptyState", "Skeleton", "PrivacyNote",
            ])
    }
}
#endif
