// One of your own boards (docs/ios/port/12-screens-trackers.md §5). Not built
// yet: this stands in its place in the frame until its builder replaces the
// file.

import SwiftUI
import TrackerKit

struct DashboardView: View {
    let dashboard: DashboardRef
    let now: Date
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            // The way back to Your trackers.
            BoardPicker().padding(.top, 6)
            Text(verbatim: "Not built yet").type(.section).foregroundStyle(Palette.dim)
        }
    }
}
