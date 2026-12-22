// What Home says when there is no day to show (docs/ios/port/
// 11-screens-home-checkin.md §3.3): it is loading, it didn't load, or nothing
// is live to log, and which of the reasons it is.

import SwiftUI
import TrackerKit

/// Each stage but the day.
struct HomeNoDay: View {
    let stage: HomeStage
    let retry: LoadRetry
    @Environment(AppRouter.self) private var router

    var body: some View {
        switch stage {
        case .failed:
            LoadFailedCard(title: "Your trackers didn’t load", offlineMessage: "They load when you’re back online.", retry: retry)
        case .loading:
            HomeLoading()
        case .notReadYet:
            EmptyState(title: "Your trackers haven’t loaded yet",
                       message: "This device needs a connection once to load them. Then Home works offline.", icon: .alert, live: true)
        case .archived(let count):
            // Nothing is "to track yet": it is all put away.
            EmptyState(title: count == 1 ? "Your tracker is archived" : "Every tracker is archived",
                       message: "Unarchive one to log it here again, or make a new one.") {
                Button("See archived trackers") { router.openArchivedTrackers() }.buttonStyle(.concept(.secondary))
            }
        case .firstDay:
            EmptyState(title: "Nothing to track yet",
                       message: "Make your first tracker. Then log it here in one tap, or let a check-in ask you about it.", icon: .plus) {
                Button("New tracker") { router.openCreate() }.buttonStyle(.concept(.primary, icon: .plus))
            }
        case .day:
            EmptyView()
        }
    }
}

private struct HomeLoading: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let isPhone = layout == .phone
        LoadingRegion(label: "Loading your day") {
            VStack(spacing: 12) {
                SkeletonBlock(height: isPhone ? 300 : 200, radius: isPhone ? Radius.hero : Radius.heroDesk)
                ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
            }
        }
    }
}
