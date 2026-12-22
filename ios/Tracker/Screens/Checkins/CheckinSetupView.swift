// A check-in's setup (docs/ios/port/11-screens-home-checkin.md §7). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct CheckinSetupView: View {
    /// `"new"` makes one.
    let id: String

    var body: some View {
        ScreenPlaceholder(title: id == "new" ? "New check-in" : "Check-in setup", detail: id)
    }
}
