// The gallery's "Fields" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/12-Fields.jsx`: examples of the primitives in
// `DesignSystem/Fields/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryFields: View {
    var body: some View {
        GalleryUnfilled(
            section: .fields, web: "12-Fields.jsx",
            primitives: [
                "Field", "TextArea", "CharCount", "SearchField",
            ])
    }
}
#endif
