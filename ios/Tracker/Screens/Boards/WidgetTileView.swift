// One chart on a board of yours (docs/ios/port/12-screens-trackers.md §5.4;
// `WidgetTile.jsx`; artboards D5, DD3): a tile on its tracker's tint with the
// chart's name, its lead figure and its picture. It opens the tracker; its
// round action edits the chart.
//
// A chart that reads a private column waits for the owner's private parts, and
// where they can't be read here it says so, never that nothing was logged.

import SwiftUI
import TrackerKit

struct WidgetTileView: View {
    let chart: DashboardViewModel.Chart
    /// How many of the board's columns it takes.
    var span = 1
    /// nil in the chart sheet, whose picture is only looked at.
    var edit: TileAction?
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let tile = chart.tile, tracker = chart.tracker, isHeld = chart.hold != nil
        let name = tracker?.nameWord(or: "the tracker")
        Tile(
            color: tracker.map { TrackerLabels.colorIdOf($0) } ?? .grey, title: tile.heading,
            offProfile: tracker.map { TrackerPage.visibilityOf($0).kind == .offProfile } ?? false, meta: isHeld ? nil : tile.meta,
            value: isHeld ? nil : tile.value, valuePending: chart.hold == .loading, unit: isHeld ? nil : tile.unit,
            valueSize: !isHeld && tile.value.utf16.count > 7 ? .sm : .md, note: note, action: edit, target: edit == nil ? nil : target,
            linkLabel: name.flatMap { edit == nil || tile.heading == $0 ? nil : "\(tile.heading). Open \($0)" },
            size: edit == nil ? .auto : .lg, span: span
        ) {
            if !isHeld, let drawing = tile.chart {
                ChartPicture(drawing: drawing, words: tile.alt, height: layout == .phone ? 56 : 64)
            } else if edit != nil {
                // With no picture its Edit still sits at the right, where every
                // other tile has it.
                Color.clear.frame(height: 0)
            }
        }
    }

    private var note: String? {
        switch chart.hold {
        case .loading: nil
        case .unavailable: FieldPrivacy.lockWords[.unavailable]
        case nil: chart.tile.note
        }
    }

    private var target: ActionTarget? { chart.tracker.map { .navigate(AppRoute.tracker(uri: $0.uri, suffix: nil)) } }
}
