// New board, and Rename the board (docs/ios/port/12-screens-trackers.md §5.2).
// Not built yet: this stands in its place until its builder replaces the file.

import SwiftUI
import TrackerKit

struct BoardNameSheet: View {
    /// The board to rename; nil makes one.
    let dashboard: DashboardRef?
    @Environment(\.dismiss) private var dismiss

    var body: some View { SheetPlaceholder(title: dashboard == nil ? "New board" : "Rename the board", close: { dismiss() }) }
}
