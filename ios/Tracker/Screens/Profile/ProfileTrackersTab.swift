// Someone's public trackers on their profile (docs/ios/port/
// 13-screens-social-you.md §5.5; `TrackersTab` in
// `src/screens/profile/Profile.jsx`; artboard D15): a tile each with what this
// week says, Track this too on it, and Report behind its dots.

import SwiftUI
import TrackerKit

struct ProfileTrackersTab: View {
    let page: ProfileModel
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(\.trackThisToo) private var trackThisToo
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.isSignedOut) private var isSignedOut

    var body: some View {
        let blocks = page.blocks, rows = page.publicTrackers
        switch ProfilePage.trackersTab(blocks, loading: page.isLoading, failed: page.failed.trackers, count: rows.count,
                                       weekLoading: page.isWeekLoading) {
        case .loading: PublicTilesSkeleton()
        case .empty:
            ProfileEmptyState(
                ProfilePage.noTrackers(failed: blocks.failed || page.failed.trackers, trust: page.trust, online: sync.online,
                                       who: page.who, signedOut: isSignedOut),
                icon: .globe, busy: page.isLoading || blocks.busy, retry: page.retry)
        case .items:
            VStack(alignment: .leading, spacing: 0) {
                // Read, not drawn: the tab over it says it to the eye.
                HiddenHeading("Public trackers")
                MinuteClock { now in PublicTilesGrid(label: "Public trackers", tiles: tiles(rows, now: now)) { trackThisToo?.copy($0) } }
            }
        }
    }

    private func tiles(_ rows: [DiscoveryRow], now: Date) -> [PublicTile] {
        let names = FriendsProfile.tileNames(rows)
        let dates = Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal))
        return zip(rows, names).map { row, name in
            let tile = FriendsProfile.trackerTile(
                row, entries: page.entries(for: row), now: now, partial: page.isWeekPartial, dates: dates, locale: clock.locale,
                viewer: store.unitsViewer)
            return PublicTile(row: row, tile: tile, name: name, more: report(row, title: tile.title, name: name))
        }
    }

    /// Never your own, and none signed out.
    private func report(_ row: DiscoveryRow, title: String, name: String) -> MoreMenu? {
        let person = page.person
        let target = ReportTarget(
            type: ReportType.tracker.rawValue, did: page.did, uri: row.uri, collection: Permalinks.splitAtUri(row.uri)?.collection,
            handle: person.handle, name: person.name, label: title)
        return ReportItems.item(target: target, viewerDid: store.did, label: "Report this tracker", services: services, router: router)
            .map { MoreMenu(label: "More: report \(name)", items: [$0]) }
    }
}

extension ProfileModel {
    /// Whom a sentence names: their first name, else their handle, else "".
    var who: String { ProfilePage.who(displayName: profile.displayName, handle: handle) }
}

/// A heading for VoiceOver alone, over what the page already says to the eye.
struct HiddenHeading: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Color.clear.frame(height: 0).accessibilityElement().accessibilityLabel(Text(verbatim: words)).heading(2)
    }
}
