// One match, to correct (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/MatchSheet.jsx`): what Edit opens on a game's row in
// History. Not built yet: `HistoryList` presents it, and its builder fills this
// file.

import SwiftUI
import TrackerKit

struct MatchSheet: View {
    let tracker: TrackerRef
    let rkey: String
    let onClose: () -> Void

    var body: some View { EmptyView() }
}
