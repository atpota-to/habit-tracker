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
    /// Puts the question; true lets the move go on (saved, or discarded).
    var ask: () async -> Bool
}

/// The sheet a page asks its question in: `ask` puts it up, and the sheet's
/// buttons `answer` it.
@MainActor @Observable final class LeaveQuestion {
    /// Whether the sheet is up.
    private(set) var isUp = false
    @ObservationIgnored private var waiting: CheckedContinuation<Bool, Never>?

    /// True once it lets the page go. Asked again meanwhile, the first is a no.
    func ask() async -> Bool {
        waiting?.resume(returning: false)
        return await withCheckedContinuation {
            waiting = $0
            isUp = true
        }
    }

    func answer(_ goes: Bool) {
        isUp = false
        waiting?.resume(returning: goes)
        waiting = nil
    }

    /// The page went from under it.
    isolated deinit { waiting?.resume(returning: false) }
}

/// The screens that can hold one: a page on a stack, or the flow over them.
nonisolated enum GuardedScreen: Hashable, Sendable {
    case page(AppRoute)
    case flow
}

extension EnvironmentValues {
    /// The page a view is drawn for, set by `RouteDestination`; nil on a
    /// place's own page and in a flow.
    @Entry var appRoute: AppRoute?
    /// In a flow's cover.
    @Entry var isInFlow = false
}

private struct AsksBeforeLeaving: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route
    @Environment(\.isInFlow) private var isInFlow
    let isDirty: () -> Bool
    let onTabChange: Bool
    let ask: () async -> Bool

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard let screen else { return }
                router.guards[screen] = LeaveGuard(isDirty: isDirty, onTabChange: onTabChange, ask: ask)
            }
            .onDisappear {
                // Under another page, or in a tab behind, it is still there to ask.
                guard let screen, !router.isAlive(screen) else { return }
                router.guards[screen] = nil
            }
    }

    private var screen: GuardedScreen? { isInFlow ? .flow : route.map(GuardedScreen.page) }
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
