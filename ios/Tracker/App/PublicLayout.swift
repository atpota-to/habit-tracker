// The app signed out (docs/ios/port/11-screens-home-checkin.md §2.15;
// `src/app/PublicLayout.jsx`, `gate.js#signedOutView`): one stack holding the
// landing, the two sign-in pages, and the public pages a link can open, each
// of those with the way in. Nothing here writes.

import SwiftUI
import TrackerKit

struct PublicLayout: View {
    @Environment(AppRouter.self) private var router

    @Environment(\.layoutMode) private var layout

    var body: some View {
        // On iPad the way in goes across the top, over the page's own bar.
        VStack(spacing: 0) {
            if layout == .desktop, case .page = router.visitor.last { PublicBar().zIndex(1) }
            stack
        }
    }

    private var stack: some View {
        @Bindable var router = router
        return NavigationStack(path: $router.visitorPath) {
            VisitorDestination(route: router.visitor.first ?? .landing(from: Paths.homePath), isRoot: true)
                .navigationDestination(for: VisitorRoute.self) { VisitorDestination(route: $0, isRoot: false) }
        }
        // A link that opens another page starts the stack over.
        .id(router.visitor.first)
    }
}

private struct VisitorDestination: View {
    let route: VisitorRoute
    let isRoot: Bool

    var body: some View {
        switch route {
        case .landing(let from): LandingView(from: from, isRoot: isRoot)
        case .createAccount(let from): CreateAccountView(from: from, isRoot: isRoot)
        case .signIn(let from): SignInView(from: from, isRoot: isRoot)
        case .page(let page): VisitorPage(route: page, isRoot: isRoot)
        }
    }
}

/// A public page, and the way in at its foot on a phone.
private struct VisitorPage: View {
    let route: AppRoute
    let isRoot: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let page = RouteDestination(route: route)
            .toolbar {
                // The first page of a shared link has nowhere to go back to.
                if isRoot, layout == .phone {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("What is \(AppInfo.name)?") { router.openLanding() }
                            .font(TypeRole.secondary.font())
                    }
                }
            }
        if layout == .phone { page.scrollFoot { PublicBar() } } else { page }
    }
}
