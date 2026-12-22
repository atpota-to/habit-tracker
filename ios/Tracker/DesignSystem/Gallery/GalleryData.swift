// The gallery's "Data display" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/20-Data.jsx`: examples of the primitives in
// `DesignSystem/Charts/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryData: View {
    var body: some View {
        GalleryUnfilled(
            section: .data, web: "20-Data.jsx",
            primitives: [
                "MiniBars", "MiniLine", "DayBoxes", "Ring", "TrendLine", "MonthGrid", "HBar", "RouteLine",
                "ProgressBar",
            ])
    }
}
#endif
