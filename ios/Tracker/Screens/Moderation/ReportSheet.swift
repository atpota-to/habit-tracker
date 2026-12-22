// A report (docs/ios/port/13-screens-social-you.md §3). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct ReportSheet: View {
    let target: ReportTarget
    let close: () -> Void

    var body: some View {
        SheetPlaceholder(title: "Report", detail: target.did, close: close)
    }
}
