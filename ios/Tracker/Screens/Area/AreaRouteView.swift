// An area's page (docs/ios/port/12-screens-trackers.md §3.3). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct AreaRouteView: View {
    let record: RecordUriState

    var body: some View {
        ScreenPlaceholder(title: "Area", detail: record.uri ?? record.status.rawValue)
    }
}
