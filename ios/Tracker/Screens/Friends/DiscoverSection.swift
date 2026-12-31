// Discover (docs/ios/port/13-screens-social-you.md §2.10; `src/screens/
// friends/Discover.jsx`): public trackers other people made, each a "Track
// this too" away, searched by name and narrowed by kind. What it says with none
// to show is `DiscoverPage`'s: never "nothing" for a feed that hasn't answered.

import SwiftUI
import TrackerKit

struct DiscoverSection: View {
    @Bindable var model: DiscoverModel
    let now: Date
    let gap: CGFloat
    @Environment(\.services) private var services
    @Environment(\.social) private var social
    @Environment(\.storeClock) private var clock
    @Environment(\.trackThisToo) private var trackThisToo
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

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
    }

    private var placeholder: some View {
        LoadingRegion(label: DiscoverPage.loading) {
            Board(label: "", minColumn: PublicTilesGrid.minColumn) {
                // As tall as a tile lands: its words in two lines on a phone's half, in one on an iPad.
                ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: layout == .desktop ? 206 : 220, radius: Radius.card) }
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
        let dates = Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)), viewer = store.unitsViewer
        return zip(rows, DiscoverPage.names(rows)).map { row, name in
            let tile = FriendsProfile.trackerTile(row, entries: [], now: now, dates: dates, locale: clock.locale, viewer: viewer)
            let report = ReportItems.item(
                target: DiscoverPage.reportTarget(row, title: tile.title), viewerDid: store.did, label: DiscoverPage.report, services: services,
                router: router)
            let words = DiscoverPage.words(row, locale: clock.locale, viewer: viewer)
            return PublicTile(
                row: row, tile: tile, name: name, more: report.map { MoreMenu(label: DiscoverPage.menuLabel(name), items: [$0]) },
                notes: notes(words), byline: words.owner)
        }
    }

    /// What it tracks, and what its owner says of it. Whose it is stands at
    /// the tile's foot.
    private func notes(_ words: DiscoverPage.Words) -> [TileNote] {
        var notes = [TileNote(words: words.tracks, phrases: words.phrases)]
        if let description = words.description { notes.append(TileNote(words: description, tone: .plain, lines: 2)) }
        return notes
    }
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
