// Your check-ins (docs/ios/port/11-screens-home-checkin.md §6;
// `src/screens/checkins/Checkins.jsx`): each one as a row that opens its setup,
// New check-in, their order, and Pause check-ins. The order is the record's, so
// Trackers groups by it too; dragging a row and its two buttons write the same.

import SwiftUI
import TrackerKit

struct CheckinsListView: View {
    @Environment(TrackerStore.self) private var store
    @Environment(LoadErrorCenter.self) private var loadErrors

    var body: some View { CheckinsListPage(retry: LoadRetry(center: loadErrors, store: store)) }
}

private struct CheckinsListPage: View {
    @Environment(TrackerStore.self) private var store
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout
    @State private var retry: LoadRetry
    @State private var isOrdering = false

    init(retry: LoadRetry) { _retry = State(initialValue: retry) }

    var body: some View {
        let page = CheckinsPage(
            checkins: store.checkins.map { CheckinsValue(raw: $0.value) }, known: store.checkinsKnown,
            settled: store.settledAt != nil || !sync.online, trackers: store.trackers, health: health?.state.trackers ?? [:],
            device: device.settings(for:))
        ScreenScaffold("Check-ins", isRoot: false) {
            switch page.stage {
            case .loading:
                LoadingRegion(label: "Loading your check-ins") {
                    SkeletonRow()
                    SkeletonRow()
                }
            case .unloaded:
                CheckinsUnloadedCard(retry: retry)
            case .empty:
                VStack(alignment: .leading, spacing: Space.s8) {
                    EmptyState(
                        title: "No check-ins yet",
                        message: "A check-in asks about a few trackers, one card at a time. Without one, you log everything from Trackers.",
                        icon: .calendar
                    ) { newButton }
                    privacy
                }
            case .list:
                list(page)
            }
        }
        .pageMeasure(checkinsMeasure)
        // Deleted on another device: with one left there is no order to change.
        .onChange(of: page.canReorder) { if !$1 { isOrdering = false } }
    }

    private func list(_ page: CheckinsPage) -> some View {
        VStack(alignment: .leading, spacing: Space.s8) {
            VStack(alignment: .leading, spacing: Space.s3) {
                CheckinsPanel(isList: true) { CheckinRows(page: page, isOrdering: isOrdering && page.canReorder) }
                privacy
            }
            if page.isFull {
                Text(verbatim: CheckinSetupState.full).type(.body, weight: .semibold).padding(.horizontal, 6)
            }
            actions(page)
            PauseAllSection()
        }
    }

    private var privacy: some View { PrivacyNote(kind: .public) { Text(verbatim: CheckinSetup.privacyLine) } }

    private var newButton: some View {
        Button("New check-in") { router.openCheckinSetup() }
            .buttonStyle(.concept(.primary, icon: .plus))
    }

    /// One over the other on a phone, each the whole width.
    @ViewBuilder private func actions(_ page: CheckinsPage) -> some View {
        let isPhone = layout == .phone
        let showsNew = !page.isFull && !isOrdering
        if showsNew || page.canReorder {
            let arrangement = isPhone ? AnyLayout(VStackLayout(spacing: Space.s3)) : AnyLayout(FlowLayout(spacing: Space.s3))
            arrangement {
                if showsNew {
                    Button("New check-in") { router.openCheckinSetup() }
                        .buttonStyle(.concept(.primary, full: isPhone, icon: .plus))
                }
                if page.canReorder {
                    Button(isOrdering ? "Done" : "Change the order") { isOrdering.toggle() }
                        .buttonStyle(.concept(isOrdering ? .primary : .secondary, full: isPhone))
                }
            }
        }
    }
}

/// The rows: each opens its setup or, while the order is being changed, moves.
private struct CheckinRows: View {
    let page: CheckinsPage
    let isOrdering: Bool
    @Environment(TrackerStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ConceptList(label: "Your check-ins") {
            ForEach(page.rows) { row in
                if isOrdering {
                    ListRow(title: row.title, subtitle: row.subtitle) {} trailing: {
                        MoveButtons(name: row.title, isFirst: row.id == page.rows.first?.id, isLast: row.id == page.rows.last?.id) {
                            take(page.moving(row.id, by: $0))
                        }
                    }
                } else {
                    let setup = AppRoute.checkinSetup(id: row.id)
                    ListRow(title: row.title, subtitle: row.subtitle, target: .navigate(setup)).opens(setup)
                }
            }
            .reorderable()
        }
        .reorderContainer(for: CheckinsPage.Row.self, isEnabled: isOrdering) { change in
            guard let moved = change.sources.first else { return }
            take(page.dropping(moved, before: change.destination.position.next))
        }
        .animation(reduceMotion ? nil : Motion.card, value: page.rows.map(\.id))
    }

    private func take(_ move: CheckinsPage.Move?) {
        guard let move else { return }
        AccessibilityNotification.Announcement(move.said).post()
        Task { await store.reorderCheckins(move.ids) }
    }
}

extension ReorderDifference.Destination.Position {
    /// What it was dropped before; nil for the end.
    fileprivate var next: ItemID? {
        switch self {
        case .before(let next): next
        case .end: nil
        @unknown default: nil
        }
    }
}
