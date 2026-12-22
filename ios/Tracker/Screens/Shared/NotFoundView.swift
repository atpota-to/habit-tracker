// An address the app has no page for (docs/ios/port/11-screens-home-checkin.md
// §2.2; `src/screens/NotFound.jsx`). Not built yet: this stands in its place in
// the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct NotFoundView: View {
    let path: String

    var body: some View {
        ScreenPlaceholder(title: "Not found", detail: path)
    }
}
