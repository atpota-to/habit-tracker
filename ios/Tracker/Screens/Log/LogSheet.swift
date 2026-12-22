// The log sheet (docs/ios/port/11-screens-home-checkin.md §8). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct LogSheet: View {
    /// Nil: the picker first.
    let trackerUri: String?
    /// The day it starts on.
    let date: String?
    /// With `edit`, the entry History edits.
    let rkey: String?
    let edit: Bool
    let close: () -> Void

    var body: some View {
        SheetPlaceholder(title: "Log", detail: [trackerUri, date, rkey].compactMap(\.self).joined(separator: " · "), close: close)
    }
}
