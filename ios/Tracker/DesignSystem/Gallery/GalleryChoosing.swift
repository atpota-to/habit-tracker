// The gallery's "Choosing" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/11-Choosing.jsx`: examples of the primitives in
// `DesignSystem/Choosing/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryChoosing: View {
    var body: some View {
        GalleryUnfilled(
            section: .choosing, web: "11-Choosing.jsx",
            primitives: [
                "Segmented", "ChoiceCard", "ChoiceGroup", "CheckboxToggleStyle", "Swatches", "ChipToggle",
                "SelectMenu", "ChipRadio", "DayPicker", "Stepper", "StarRating",
            ])
    }
}
#endif
