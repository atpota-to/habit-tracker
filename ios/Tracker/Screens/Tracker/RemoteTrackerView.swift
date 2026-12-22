// Someone else's tracker (docs/ios/port/12-screens-trackers.md §9). Not built
// yet: this stands in its place in the frame until its builder replaces the
// file.

import SwiftUI
import TrackerKit

struct RemoteTrackerView: View {
    let uri: String

    var body: some View { ScreenPlaceholder(title: "Tracker", detail: uri) }
}
