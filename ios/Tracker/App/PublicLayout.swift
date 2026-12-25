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
        .environment(\.pageOpener, router)
        // A link that opens another page starts the stack over.
        .id(router.visitor.first)
    }
}

/// The visitor's stack holds more than pages, so a link's page goes on it here.
extension AppRouter: PageOpener {
    func openPage(_ value: AnyHashable) {
        if let route = value.base as? AppRoute { visit(route) }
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
    @State private var namesNobody = false
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        // The first page of a shared link has nowhere to go back to, and nor has
        // one whose handle nobody has: the profile under it would be nobody's.
        // On iPad the brand over the page leads to the landing.
        let leadsToLanding = (isRoot || namesNobody) && layout == .phone
        let page = RouteDestination(route: route)
            .toolbar {
                if leadsToLanding {
                    ToolbarItem(placement: .topBarLeading) {
                        // The bar offers it hardly any width, and would break its words;
                        // and it keeps them small, so a long press shows them large.
                        BackLink(LandingLink.title, link: true, target: .perform { router.openLanding() }).fixedSize()
                            .accessibilityShowsLargeContentViewer()
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            .navigationBarBackButtonHidden(namesNobody)
            .toolbarVisibility(barIsEmpty ? .hidden : .automatic, for: .navigationBar)
            .safeAreaPadding(.top, barIsEmpty ? Space.s8 : 0)
            .environment(\.barLeadsToLanding, leadsToLanding)
            .environment(\.backTitle, isProfile ? "Profile" : nil)
            .onPreferenceChange(NamesNobody.self) { namesNobody = $0 }
        if layout == .phone { page.scrollFoot { PublicBar() } } else { page }
    }

    /// A challenge opened by its link has no way back and nothing for a visitor
    /// to share or report, so on iPad its bar would be a gap over the page. The
    /// page stands as far under the way in as the web's instead.
    private var barIsEmpty: Bool {
        if isRoot, layout == .desktop, case .challenge = route { true } else { false }
    }

    /// Whose the page over it is, said short, as the web's Back says it.
    private var isProfile: Bool {
        if case .profile = route { true } else { false }
    }
}
