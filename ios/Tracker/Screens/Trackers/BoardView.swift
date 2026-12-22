// The board (docs/ios/port/12-screens-trackers.md §4). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct BoardView: View {
    var body: some View {
        ScreenPlaceholder(title: "Trackers", isRoot: true, detail: "Board")
    }
}
