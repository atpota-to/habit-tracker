// A group's page (docs/ios/port/13-screens-social-you.md §6). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct GroupPageView: View {
    /// The space's URI.
    let uri: String

    var body: some View {
        ScreenPlaceholder(title: "Group", detail: uri)
    }
}
