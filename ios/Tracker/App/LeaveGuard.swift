// Leaving a page that holds unsaved changes (docs/ios/port/11-screens-home-checkin.md
// §2.1, §7.1; 12-screens-trackers.md §10.11; I-79). The page keeps its own
// question ("Save your changes?"); the router asks it before it moves the page
// away, and before an account change empties every stack. The page's own back
// button asks for itself.

import Observation
import SwiftUI

/// One screen's question.
@MainActor struct LeaveGuard {
    /// Whether there is anything to ask about.
    var isDirty: () -> Bool
    /// Asked on a change of tab too: a check-in's setup, which the web leaves
    /// then. A tracker's settings stay alive in their tab, so they aren't.
    var onTabChange = false
    /// Whether the page that holds the question is still drawn.
    var isShown: () -> Bool = { true }
    /// Puts the question; true lets the move go on (saved, or discarded).
    var ask: () async -> Bool
}

/// A page's question, waiting for its answer. `ask` puts its sheet up, and the
/// sheet's buttons `settle` it.
@MainActor @Observable final class LeaveQuestion<Kind: Sendable> {
    /// What it asks, while the sheet is up.
    private(set) var asked: Kind?
    @ObservationIgnored private var waiting: CheckedContinuation<Bool, Never>?

    /// Whether the sheet is up.
    var isUp: Bool { asked != nil }

    /// Puts it, and waits; true lets the page go. Asked again meanwhile, the
    /// first is a no, and so is an account changing under it.
    func ask(_ kind: Kind) async -> Bool {
        settle(false)
        asked = kind
        return await withTaskCancellationHandler {
            await withCheckedContinuation { waiting = $0 }
        } onCancel: {
            Task { @MainActor in self.settle(false) }
        }
    }

    func settle(_ goes: Bool) {
        asked = nil
        let waiting = waiting
        self.waiting = nil
        waiting?.resume(returning: goes)
    }

    /// The page went from under it.
    isolated deinit { waiting?.resume(returning: false) }
}

extension LeaveQuestion where Kind == Void {
    /// The one question a page has.
    func ask() async -> Bool { await ask(()) }
}

/// The screens that can hold one: a page on a stack, the flow over them, or the
/// Edit profile sheet.
nonisolated enum GuardedScreen: Hashable, Sendable {
    case page(AppRoute)
    case flow
    case editProfile
}

extension EnvironmentValues {
    /// The page a view is drawn for, set by `RouteDestination`; nil on a
    /// place's own page and in a flow.
    @Entry var appRoute: AppRoute?
    /// In a flow's cover.
    @Entry var isInFlow = false
    /// In the Edit profile sheet.
    @Entry var isInEditProfile = false
}

private struct AsksBeforeLeaving: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route
    @Environment(\.isInFlow) private var isInFlow
    @Environment(\.isInEditProfile) private var isInEditProfile
    let isDirty: () -> Bool
    let onTabChange: Bool
    let ask: () async -> Bool
    /// Gone with the page, which its closures outlive.
    private final class Presence {}
    @State private var presence = Presence()

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard let screen else { return }
                router.guards[screen] = LeaveGuard(
                    isDirty: isDirty, onTabChange: onTabChange, isShown: { [weak presence = presence] in presence != nil }, ask: ask)
            }
            .onDisappear {
                // Under another page, or in a tab behind, it is still there to ask.
                guard let screen, !router.isAlive(screen) else { return }
                router.guards[screen] = nil
            }
    }

    private var screen: GuardedScreen? {
        if isInEditProfile { return .editProfile }
        return isInFlow ? .flow : route.map(GuardedScreen.page)
    }
}

extension View {
    /// The router asks `ask` before a move that would take this screen away
    /// while `isDirty`; false keeps it where it is.
    func asksBeforeLeaving(when isDirty: @escaping () -> Bool, onTabChange: Bool = false,
                           ask: @escaping () async -> Bool) -> some View {
        modifier(AsksBeforeLeaving(isDirty: isDirty, onTabChange: onTabChange, ask: ask))
    }

    /// Beside `asksBeforeLeaving`, on a page further in: while `isDirty` the
    /// system's back button and its swipe, which no question can hold back,
    /// give way to a button that asks first.
    func guardsBack(when isDirty: Bool) -> some View { modifier(GuardsBack(isDirty: isDirty)) }
}

private struct GuardsBack: ViewModifier {
    @Environment(AppRouter.self) private var router
    let isDirty: Bool

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(isDirty)
            .toolbar {
                if isDirty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back", systemImage: "chevron.backward") { router.goBack() }
                    }
                }
            }
    }
}
