// A page that couldn't be made (docs/ios/port/11-screens-home-checkin.md §2.14;
// `src/app/RouteError.jsx`): in the shell with the tabs or the sidebar as the
// way out, in a flow with Leave.

import SwiftUI
import TrackerKit

struct ScreenErrorView: View {
    /// Makes the page's model again.
    let reload: () -> Void
    @Environment(AppRouter.self) private var router
    @Environment(\.isInFlow) private var isInFlow
    @Environment(\.appRoute) private var route

    var body: some View {
        if isInFlow {
            FocusScreen("Something went wrong", exit: FocusExit("Leave", accessibilityLabel: "Leave this page") { router.goBack() }) {
                FocusColumn {
                    Text(verbatim: "Something went wrong").type(.title).accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
                    DidNotLoad(reload: reload)
                }
            }
        } else {
            ScreenScaffold("Something went wrong", isRoot: route == nil) { DidNotLoad(reload: reload) }
        }
    }

    /// Changes are said to be kept only to someone who can have some here:
    /// never a visitor.
    static func words(changesKept: Bool) -> String {
        changesKept ? "Your changes are kept. Reload to try again." : "Reload to try again."
    }
}

private struct DidNotLoad: View {
    let reload: () -> Void
    @Environment(AuthSession.self) private var auth

    var body: some View {
        VStack(spacing: Space.s3) {
            ConceptIconView(.alert, size: 22).foregroundStyle(Palette.dim)
            Text(verbatim: "This page didn’t load").type(.section).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader).accessibilityHeading(.h2)
            Text(verbatim: ScreenErrorView.words(changesKept: auth.isAuthenticated || (!auth.isReady && auth.hadSession)))
                .type(.body).foregroundStyle(Palette.dim).multilineTextAlignment(.center)
            Button("Reload", action: reload).buttonStyle(.concept(.secondary, size: .sm))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.s8)
    }
}
