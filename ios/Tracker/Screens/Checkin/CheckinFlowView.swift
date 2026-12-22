// A check-in (docs/ios/port/11-screens-home-checkin.md §4). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct CheckinFlowView: View {
    let id: String

    var body: some View {
        FlowPlaceholder(title: "Check-in", surface: .checkin, exit: "Leave", detail: id)
    }
}
