// Discover (docs/ios/port/13-screens-social-you.md §2.10; `src/screens/
// friends/Discover.jsx`): public trackers other people made, each a "Track
// this too" away, searched by name and narrowed by kind. A tile says what kind
// of tracker it is and whose, and nothing of its goal, its description or its
// owner's figures; a press on it opens those in a sheet (`DiscoverSheet`).
// What it says with none to show is `DiscoverPage`'s: never "nothing" for a
// feed that hasn't answered.

import SwiftUI
import TrackerKit

struct DiscoverSection: View {
    @Bindable var model: DiscoverModel
    let gap: CGFloat
    @Environment(\.services) private var services
    @Environment(\.social) private var social
    @Environment(\.trackThisToo) private var trackThisToo
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    /// The tile whose sheet is open.
    @State private var detail: OpenDetail?
    /// What a press in that sheet asked for, done once it has closed.
    @State private var after: (row: DiscoveryRow, then: DiscoverSheet.Then)?

    var body: some View {
        let items = model.items
        VStack(alignment: .leading, spacing: 0) {
            HiddenHeading(DiscoverPage.heading)
            VStack(alignment: .leading, spacing: gap) {
                if DiscoverPage.showsTools(model.status) { DiscoverTools(model: model) }
                switch DiscoverPage.body(
                    model.status, isSearching: model.isSearching, count: items.count,
                    isNarrowed: !JSText.trim(model.search).isEmpty || model.kind != "all", live: social?.appView.live == true) {
                case .loading: placeholder
                case .empty(let empty): none(empty)
                case .tiles:
                    PublicTilesGrid(label: DiscoverPage.heading, tiles: tiles(items)) { trackThisToo?.copy($0) }
                    if model.hasMore {
                        Button(DiscoverPage.showMore) { model.loadMore() }
                            .buttonStyle(.concept(.secondary, size: .sm, busy: model.isLoadingMore, busyLabel: DiscoverPage.loadingMore))
                            .frame(maxWidth: .infinity)
                            .padding(.top, Space.s2)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: DiscoverPage.heading))
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .sheet(item: $detail, onDismiss: finish) { open in
            DiscoverSheet(row: open.row) { after = (open.row, $0) }
        }
    }

    /// The sheet has gone: now the copy, or the page it led to.
    private func finish() {
        guard let (row, then) = after else { return }
        after = nil
        switch then {
        case .track: trackThisToo?.copy(row)
        case .openCopy(let uri): _ = router.openTracker(uri)
        case .profile: _ = router.openProfile(row.did, hint: PersonRef(did: row.did, handle: row.handle))
        }
    }

    private var placeholder: some View {
        LoadingRegion(label: DiscoverPage.loading) {
            Board(label: "", minColumn: PublicTilesGrid.minColumn) {
                // As tall as a tile lands: its chip, its name, its kind, whose it is and its action.
                ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: layout == .desktop ? 206 : 202, radius: Radius.card) }
            }
        }
    }

    private func none(_ empty: DiscoverPage.Empty) -> some View {
        let icon: ConceptIcon = switch empty.icon {
        case .globe: .globe
        case .offline: .offline
        case .alert: .alert
        case .search: .search
        }
        return EmptyState(title: empty.title, message: empty.message, icon: icon, live: empty.announced) {
            if empty.triesAgain { TryAgainButton(size: .sm, onRetry: model.retry) }
        }
        .id(empty.title)
    }

    private func tiles(_ rows: [DiscoveryRow]) -> [PublicTile] {
        zip(rows, DiscoverPage.names(rows)).map { row, name in
            let tile = FriendsProfile.discoverTile(row)
            let report = ReportItems.item(
                target: DiscoverPage.reportTarget(row, title: tile.title), viewerDid: store.did, label: DiscoverPage.report, services: services,
                router: router)
            return PublicTile(
                row: row, tile: tile, name: name, more: report.map { MoreMenu(label: DiscoverPage.menuLabel(name), items: [$0]) },
                byline: DiscoverPage.byline(row), target: .perform { detail = OpenDetail(row: row) }, linkLabel: DiscoverPage.opens(name))
        }
    }
}

/// The tracker whose sheet is open.
private struct OpenDetail: Identifiable {
    let row: DiscoveryRow

    var id: String { row.uri }
}

/// The search by name, and the two choices beside it, which go under it where
/// there is no room.
private struct DiscoverTools: View {
    @Bindable var model: DiscoverModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s2) {
                field.frame(minWidth: 240, maxWidth: .infinity)
                choices
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                field
                FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) { choices }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: DiscoverPage.search))
    }

    private var field: some View {
        ConceptSearchField(label: DiscoverPage.search, text: $model.search, prompt: DiscoverPage.prompt, size: .sm) {}
    }

    @ViewBuilder private var choices: some View {
        SelectMenu(
            label: "Kind", lead: "Kind", look: .outline, options: FriendsProfile.discoverKinds.map { SelectItem(value: $0.value, title: $0.label) },
            selection: $model.kind)
        SelectMenu(
            label: "Sort by", lead: "Sort", look: .outline,
            options: [DiscoverySort.popular, .recent].map { SelectItem(value: $0, title: DiscoverPage.sortLabel($0)) }, selection: $model.sort)
    }
}
