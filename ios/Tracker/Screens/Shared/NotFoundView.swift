// An address the app has no page for (docs/ios/port/11-screens-home-checkin.md
// §12; `src/screens/notfound/NotFound.jsx`), and a profile with a tab nobody
// has, which says so in its own words (13-screens-social-you.md §5.1).

import SwiftUI
import TrackerKit

struct NotFoundView: View {
    /// The address, as it was opened.
    let path: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        if DeepLink.isUnknownProfileTab(path) {
            ScreenScaffold("Not found", isRoot: false) {
                EmptyState(title: ProfilePage.noSuchPage.title, message: ProfilePage.noSuchPage.text, icon: .alert)
            }
        } else {
            ScreenScaffold("Page not found", isRoot: false) {
                EmptyState(title: "Nothing lives at this address", message: "The link may be old, or the page may have moved.") {
                    Button("Go to Home") { router.openHome() }.buttonStyle(.concept(.primary, size: .sm))
                }
            }
        }
    }
}

#if DEBUG
#Preview("NotFoundView") {
    NotFoundView(path: "/nowhere").appEnvironment(.preview())
}
<<<<<<< HEAD
#endif
=======

#Preview("A tab nobody has") {
    NotFoundView(path: "/profile/mira.test/nonsense").appEnvironment(.preview())
}
>>>>>>> claude/ios-app-build
