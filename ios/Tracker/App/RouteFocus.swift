// Where VoiceOver lands after moving between pages
// (docs/ios/port/11-screens-home-checkin.md §2.17; `src/app/useRouteFocus.js`).
// A push is the system's. Going back lands on the control that opened the page
// you left, as a sheet hands focus back when it closes, or on the page's title
// when that control is gone.
//
// A row says which page it opens (`.opens(_:)`) and a page says which text is
// its title (`.pageTitle()`); the router tells this which page was left.

import SwiftUI
import TrackerKit

@MainActor @Observable final class RouteFocus {
    /// The page just left, until its opener or the title takes focus.
    private(set) var returning: AppRoute?
    /// Counts the returns, so a second one from the same page is another.
    private(set) var turn = 0
    @ObservationIgnored private var settle: Task<Void, Never>?
    /// How long the rows have to come back before the title takes focus (the
    /// web looks for up to 20 frames).
    private static let wait: Duration = .milliseconds(340)

    /// A page went from the top of its stack.
    func left(_ route: AppRoute) {
        returning = route
        turn += 1
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(for: Self.wait)
            guard !Task.isCancelled, let self, self.returning != nil else { return }
            self.toTitle += 1
            self.returning = nil
        }
    }

    /// The opener was found and took it.
    func settled() {
        settle?.cancel()
        settle = nil
        returning = nil
    }

    /// Bumped when the title is to take focus: nothing on the page opened the
    /// one that was left, or what focus was on has gone (the running clock).
    private(set) var toTitle = 0

    func focusTitle() {
        settled()
        toTitle += 1
    }

    /// Bumped when the page's main action at its foot is to take focus: what
    /// focus was on has gone, and the action is what comes next (a discarded
    /// clock, then Start).
    private(set) var toFoot = 0

    func focusFoot() {
        settled()
        toFoot += 1
    }

    func clear() { settled() }

    /// Whether a row opening `route` is where Back from `left` lands: the same
    /// page, or another page of the same record.
    static func opener(_ route: AppRoute, for left: AppRoute) -> Bool {
        if route == left { return true }
        guard let a = route.recordURI, let b = left.recordURI else { return false }
        return a == b
    }
}

extension AppRouter {
    /// Whether a page on `place`'s stack may take focus: an iPad keeps the
    /// other places drawn behind the one showing.
    func isShowing(_ place: Place?) -> Bool { place == nil || place == selectedTab }

    /// Whether a page there is the one you are looking at: a flow's cover
    /// leaves what is under it in the window.
    func isInFront(place: Place?, isInFlow: Bool) -> Bool { isInFlow == (flow != nil) && (isInFlow || isShowing(place)) }
}

private struct OpensRoute: ViewModifier {
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.place) private var place
    @AccessibilityFocusState private var focused: Bool
    let route: AppRoute

    func body(content: Content) -> some View {
        content
            .accessibilityFocused($focused)
            .onAppear(perform: take)
            .onChange(of: router?.focus.turn) { take() }
    }

    private func take() {
        guard let router, router.isShowing(place), let left = router.focus.returning, RouteFocus.opener(route, for: left) else { return }
        focused = true
        router.focus.settled()
    }
}

private struct PageTitle: ViewModifier {
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.place) private var place
    @AccessibilityFocusState private var focused: Bool
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .accessibilityFocused($focused)
            .onAppear { isShown = true }
            .onDisappear { isShown = false }
            .onChange(of: router?.focus.toTitle) { if isShown, router?.isShowing(place) != false { focused = true } }
    }
}

private struct TakesFootFocus: ViewModifier {
    @Environment(AppRouter.self) private var router: AppRouter?
    @AccessibilityFocusState private var focused: Bool
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .accessibilityFocused($focused)
            .onAppear { isShown = true }
            .onDisappear { isShown = false }
            .onChange(of: router?.focus.toFoot) { if isShown { focused = true } }
    }
}

extension View {
    /// This control opens `route`: Back from there puts VoiceOver on it again.
    func opens(_ route: AppRoute) -> some View { modifier(OpensRoute(route: route)) }

    /// The page's title: where Back lands when nothing here opened the page left.
    func pageTitle() -> some View { modifier(PageTitle()) }

    /// The page's main action: where `focusFoot` lands.
    func footAction() -> some View { modifier(TakesFootFocus()) }
}
