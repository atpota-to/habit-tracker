// A workout's import from a file (docs/ios/port/12-screens-trackers.md §7.13). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct ImportSheet: View {
    let trackerUri: String
    let close: () -> Void

    var body: some View {
        SheetPlaceholder(title: "Import from a file", detail: trackerUri, close: close)
    }
}
