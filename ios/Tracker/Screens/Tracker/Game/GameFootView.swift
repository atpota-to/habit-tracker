// A game's foot: Start a match, Log a past one, or End (docs/ios/port/
// 12-screens-trackers.md §8.4; `src/screens/tracker/game/GameFoot.jsx`). Not
// built yet: `TrackerFootView` places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct GameFootView: View {
    let tracker: TrackerRef
    var size: ButtonSize = .lg

    var body: some View { EmptyView() }
}
