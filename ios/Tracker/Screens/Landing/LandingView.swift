// The landing (docs/ios/port/11-screens-home-checkin.md §10). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct LandingView: View {
    /// Where a sign-in started here returns to.
    let from: String
    /// False over a page a link opened: the system's Back goes to that page.
    let isRoot: Bool
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ScreenPlaceholder(title: AppInfo.tagline, isRoot: isRoot, detail: from)
            .safeAreaInset(edge: layout == .phone ? .bottom : .top) { PublicBar() }
    }
}
