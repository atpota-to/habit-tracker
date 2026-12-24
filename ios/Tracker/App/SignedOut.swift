// Nobody is signed in (docs/ios/port/11-screens-home-checkin.md §2.15;
// `hooks/useSignedOut.js`): a public page drops everything that would write.

import SwiftUI
import TrackerKit

extension EnvironmentValues {
    /// Known only once the session check is done: a page never drops its
    /// controls while it is still asking.
    @Entry var isSignedOut = false

    /// The bar over a visitor's page says "What is [App name]?" where Back
    /// would be (`usePublicBack`'s `link`), so the page doesn't offer it again.
    @Entry var barLeadsToLanding = false
}

/// The page's link names an account by a handle nobody has (`RecordPage`,
/// `AccountPage`): it has no owner whose profile Back could go to.
struct NamesNobody: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// "What is [App name]?": a visitor's way on from a link that shows nothing.
/// Nothing where the bar over the page has it, and nothing signed in.
struct LandingLink: View {
    var size: ButtonSize = .sm
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.barLeadsToLanding) private var isInBar
    @Environment(AppRouter.self) private var router

    /// The words, here and in the bar.
    static let title = "What is \(AppInfo.name)?"

    var body: some View {
        if isSignedOut, !isInBar {
            Button(Self.title) { router.openLanding() }.buttonStyle(.concept(.secondary, size: size))
        }
    }
}
