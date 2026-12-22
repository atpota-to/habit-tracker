// The gallery's "Shell" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/24-Shell.jsx`: examples of the primitives in
// `DesignSystem/Shell/` and `DesignSystem/Layout/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryShell: View {
    var body: some View {
        GalleryUnfilled(
            section: .shell, web: "24-Shell.jsx",
            primitives: [
                "SidebarColumn", "PageBody", "PageColumns", "ScrollEdges", "ScrollFoot", "FocusBar",
                "StepList",
            ])
    }
}
#endif
