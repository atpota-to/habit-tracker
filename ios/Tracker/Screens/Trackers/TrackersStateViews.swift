// What stands in for trackers that aren't there (docs/ios/port/
// 12-screens-trackers.md §2.7, §4.5; `Trackers.jsx#ListState`): still loading, a
// load that failed, none yet, and none that match. `ListState` has the words and
// the order.

import SwiftUI
import TrackerKit

struct ListStateView: View {
    private let state: ListState
    @Environment(AppRouter.self) private var router
    @Environment(OnboardingState.self) private var onboarding
    @Environment(\.layoutMode) private var layout

    init(_ state: ListState) { self.state = state }

    var body: some View {
        switch state {
        case .loading:
            LoadingRegion(label: ListState.loadingLabel) {
                ForEach(0..<4, id: \.self) { _ in SkeletonRow() }
            }
        case .failed:
            card(icon: .alert) { TryAgainButton() }
        case .offline:
            card(icon: .offline) {}
        case .empty:
            card {
                // A phone has New up in its title.
                if layout == .desktop {
                    Button(ListState.newTracker) { router.openCreate() }.buttonStyle(.concept(.primary, icon: .plus))
                }
                Button(ListState.ideas) { onboarding.show() }.buttonStyle(.concept(.secondary))
            }
        case .noMatch:
            card {
                Button(ListState.clearSearch) { router.trackersView.query = "" }.buttonStyle(.concept(.secondary))
            }
        }
    }

    private func card(icon: ConceptIcon? = nil, @ViewBuilder actions: () -> some View = { EmptyView() }) -> some View {
        EmptyState(title: state.title ?? "", message: state.message, icon: icon, live: state.isAnnounced, actions: actions)
    }
}
