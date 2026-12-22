// The match in play and its scorecard (docs/ios/port/12-screens-trackers.md
// §8.4; `src/screens/tracker/game/GameParts.jsx#GameTop`). Not built yet: the
// tracker's page places it, and its builder fills this file.

import SwiftUI
import TrackerKit

struct GameTopView: View {
    let tracker: TrackerRef
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false

    var body: some View { EmptyView() }
}
