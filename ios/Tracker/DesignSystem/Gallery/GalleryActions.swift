// The gallery's "Actions" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/10-Actions.jsx`: examples of the primitives in
// `DesignSystem/Actions/` and `DesignSystem/Foundations/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryActions: View {
    var body: some View {
        GalleryUnfilled(
            section: .actions, web: "10-Actions.jsx",
            primitives: [
                "ConceptButtonStyle", "IconButton", "Pick", "PickGroup", "JustDone", "ActionLink", "KbdHint",
            ])
    }
}
#endif
