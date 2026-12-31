// Someone's public trackers as tiles (docs/ios/port/13-screens-social-you.md
// §5.6; `src/screens/profile/PublicTiles.jsx`; artboard D15, and web spec
// §10.46 for the head): a profile's Trackers, and Discover on Friends. Each is
// on its tracker's colour and leads with its emoji and its name, then what
// anyone could read of it (on Discover only what kind it is), and one action:
// "Track this too", or, once you have your copy, "Tracking it", the way to it.
// Signed out there is no action. Discover's tile is a button too: a press
// opens the rest of what it is in a sheet (`DiscoverSheet`); a profile's
// opens nothing.

import SwiftUI
import TrackerKit

/// One of them.
struct PublicTile: Identifiable {
    var row: DiscoveryRow
    var tile: TrackerTile
    /// What its action and its dots call it, where the title alone wouldn't
    /// tell it from the next tile's: "Run (2)", "Run by @jonas.bsky.social".
    var name: String?
    /// Its dots: Report. A long press offers the same.
    var more: MoreMenu?
    var caption: String?
    /// Whose it is, at the tile's foot: Discover's "@jonas.bsky.social".
    var byline: String?
    /// Where a press on the tile leads (Discover's sheet), and what that button
    /// is called.
    var target: ActionTarget?
    var linkLabel: String?

    var id: String { row.uri }
}

struct PublicTilesGrid: View {
    private let label: String
    private let tiles: [PublicTile]
    private let track: (DiscoveryRow) -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router
    @Environment(\.isSignedOut) private var isSignedOut

    /// The least a column is wide.
    static let minColumn: CGFloat = 200

    /// - Parameters:
    ///   - label: What the grid holds: "Public trackers".
    ///   - track: Makes your copy of one.
    init(label: String, tiles: [PublicTile], track: @escaping (DiscoveryRow) -> Void) {
        self.label = label
        self.tiles = tiles
        self.track = track
    }

    var body: some View {
        let copies = isSignedOut ? [:] : store.copiesBySource
        if tiles.count > LongPage.over {
            LongBoard(label: label, minColumn: Self.minColumn, items: tiles) { _ in 1 } tile: { drawn($0, copy: copies[$0.row.uri]) }
        } else {
            Board(label: label, minColumn: Self.minColumn) {
                ForEach(tiles) { drawn($0, copy: copies[$0.row.uri]) }
            }
        }
    }

    private func drawn(_ item: PublicTile, copy: RepoRecord?) -> some View {
        let tile = item.tile
        return Tile(
            color: TrackerLabel(rawValue: tile.color), emoji: tile.emoji, title: tile.title, titleSize: .lg, more: item.more,
            value: tile.value, unit: tile.unit, valueSize: .sm,
            note: tile.quote.map { "“\($0.text)”" } ?? tile.note,
            noteLines: tile.quote == nil ? nil : 3, byline: item.byline, caption: item.caption,
            action: action(item, copy: copy), target: item.target, linkLabel: item.target == nil ? nil : item.linkLabel, size: .auto)
            .contextMenu { if let more = item.more { MenuItems(more.items) } }
    }

    private func action(_ item: PublicTile, copy: RepoRecord?) -> TileAction? {
        guard let action = ProfilePage.tileAction(copied: copy != nil, own: store.ownRecords, signedOut: isSignedOut) else { return nil }
        let label = action.label(item.name ?? item.tile.title)
        return switch action {
        case .open: TileAction(label: label, icon: .check, text: action.text) { if let copy { router.openTracker(copy.uri) } }
        case .track: TileAction(label: label, icon: .plus, text: action.text) { track(item.row) }
        case .waits(let wait, let busy):
            TileAction(label: label, icon: .plus, text: action.text, held: !busy, busy: busy) { toasts.push(wait.toast) }
        }
    }
}

/// The grid while their trackers are read, each block as tall as a tile lands,
/// so nothing moves.
struct PublicTilesSkeleton: View {
    @Environment(\.layoutMode) private var layout
    @Environment(\.isSignedOut) private var isSignedOut

    var body: some View {
        LoadingRegion(label: "Loading their trackers") {
            Board(label: "", minColumn: PublicTilesGrid.minColumn) {
                ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: height, radius: Radius.cardLarge) }
            }
        }
    }

    /// A tile with its action, or without one signed out: the chip and the
    /// name's line over a figure and its note.
    private var height: CGFloat { (isSignedOut ? 160 : 212) + (layout == .desktop ? 4 : 0) }
}
