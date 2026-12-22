// An address the app has no page for (docs/ios/port/11-screens-home-checkin.md
// §12; `src/screens/notfound/NotFound.jsx`).

import SwiftUI
import TrackerKit

struct NotFoundView: View {
    /// The address, as it was opened.
    let path: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScreenScaffold("Page not found", isRoot: false) {
            EmptyState(title: "Nothing lives at this address", message: "The link may be old, or the page may have moved.") {
                Button("Go to Home") { router.openHome() }.buttonStyle(.concept(.primary, size: .sm))
            }
        }
    }
}

#if DEBUG
#Preview("NotFoundView") {
    NotFoundView(path: "/nowhere").appEnvironment(.preview())
}
#endif
