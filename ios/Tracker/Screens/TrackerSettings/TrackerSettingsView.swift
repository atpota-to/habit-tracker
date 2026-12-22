// A tracker's settings, whole or one section (docs/ios/port/12-screens-trackers.md §10). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct TrackerSettingsView: View {
    let record: RecordUriState
    let section: TrackerSettingsSection?

    var body: some View {
        ScreenPlaceholder(title: "Settings", detail: [record.uri ?? record.status.rawValue, section?.rawValue].compactMap(\.self).joined(separator: " · "))
    }
}
