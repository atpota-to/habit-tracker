// The gallery's "Check-in" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/22-Checkin.jsx`: examples of the primitives in
// `DesignSystem/Checkin/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryCheckin: View {
    var body: some View {
        GalleryUnfilled(
            section: .checkin, web: "22-Checkin.jsx",
            primitives: [
                "SegmentedProgress", "CheckinHero", "CheckinCatchUp", "CheckinCard", "RatingInput",
                "AmountInput", "RepeatForm", "YesNoInput", "CountInput", "NoteInput", "ClockFace", "UndoStrip",
                "CheckinQueue", "CheckinPanel",
            ])
    }
}
#endif
