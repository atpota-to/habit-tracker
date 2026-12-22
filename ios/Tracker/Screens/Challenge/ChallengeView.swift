// A challenge (docs/ios/port/13-screens-social-you.md §7). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct ChallengeView: View {
    let record: RecordUriState

    var body: some View {
        ScreenPlaceholder(title: "Challenge", detail: record.uri ?? record.status.rawValue)
    }
}
