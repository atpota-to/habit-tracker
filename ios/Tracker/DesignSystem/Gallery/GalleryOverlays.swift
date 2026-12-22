// The gallery's "Overlays" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/14-Overlays.jsx`: examples of the primitives in
// `DesignSystem/Overlays/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryOverlays: View {
    var body: some View {
        GalleryUnfilled(
            section: .overlays, web: "14-Overlays.jsx",
            primitives: [
                "SheetScaffold", "ConfirmSheet", "MoreMenu", "ToastView",
            ])
    }
}
#endif
