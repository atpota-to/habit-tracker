// One check-in and its thread (docs/ios/port/13-screens-social-you.md §2). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct ActivityView: View {
    let record: RecordUriState

    var body: some View {
        ScreenPlaceholder(title: "Check-in", detail: record.uri ?? record.status.rawValue)
    }
}
