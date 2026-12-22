// A tracker's metrics (docs/ios/port/12-screens-trackers.md §7.11;
// `src/screens/tracker/MetricTiles.jsx`): a tile for each on its page, a row
// for each in the board's inspector. Read only. Every word and figure is
// `TrackerPage.metricTiles`'.
//
// Someone else's tracker reads its entries over the network, and `hold` says
// where that read is; a read that didn't finish is never "Nothing". With no
// metrics nothing is drawn at all.

import SwiftUI
import TrackerKit

/// Where the read of someone else's entries is.
nonisolated enum MetricHold: Sendable, Hashable, CaseIterable {
    /// Nothing is read: the tracker has no metrics to read for.
    case idle
    case loading, failed, partial, offline

    /// What stands in the tiles' place; nil where they are drawn.
    var words: String? {
        switch self {
        case .idle, .loading: nil
        case .failed, .partial: "These figures didn’t load."
        case .offline: "These figures load once you’re back online."
        }
    }
}

struct MetricTilesView: View {
    let tiles: [MetricTile]
    let tracker: TrackerRef
    /// In the board's inspector.
    var compact = false
    var hold: MetricHold?
    /// Try again is being answered.
    var busy = false
    var onRetry: (() -> Void)?

    var body: some View {
        if hold != .idle, !tiles.isEmpty {
            if let hold, let words = hold.words {
                HoldLine(words: words, isOffline: hold == .offline, busy: busy, onRetry: onRetry)
            } else {
                Group {
                    if compact { rows } else { board }
                }
                .modifier(Loads(isLoading: hold == .loading || tiles.contains(where: \.pending)))
            }
        }
    }

    /// Only the figure waits: the period and the target are the record's.
    private func waits(_ tile: MetricTile) -> Bool { hold == .loading || tile.pending }

    private var board: some View {
        Board(label: "Metrics") {
            ForEach(tiles) { tile in
                let waits = waits(tile)
                Tile(
                    color: TrackerLabels.colorIdOf(tracker.tracker.color), title: tile.label,
                    value: waits || tile.figure.isEmpty ? nil : tile.figure, valuePending: waits,
                    unit: waits || tile.unit.isEmpty ? nil : tile.unit, valueSize: tile.valueSize == .sm ? .sm : .md,
                    note: LineBreaks.keepUnit(tile.note).flatMap { $0.isEmpty ? nil : $0 }, size: .auto
                ) {
                    // The figure and the target are printed.
                    if !waits, let bar = tile.bar { ProgressBar(value: bar.value, max: bar.max, tone: .tint) }
                }
            }
        }
    }

    private var rows: some View {
        ConceptList(label: "Metrics") {
            ForEach(tiles) { tile in
                let waits = waits(tile), note = LineBreaks.keepUnit(tile.subNote) ?? ""
                if waits || !note.isEmpty {
                    // Read as a tile is: the name, the figure, then the note.
                    ListRow(
                        title: tile.label,
                        a11yValue: [waits ? "" : tile.reading, tile.subNote].filter { !$0.isEmpty }.joined(separator: ", "),
                        size: note.isEmpty ? .sm : .auto, leading: { EmptyView() },
                        subtitle: { if !note.isEmpty { Text(verbatim: note) } },
                        value: { if waits { SkeletonBlock(width: 56, height: 14) } else { Text(verbatim: tile.reading) } })
                } else {
                    ListRow(title: tile.label, value: ListRowValue(tile.reading), size: .sm)
                }
            }
        }
    }
}

/// Says once that something here is still on its way. What isn't stays to be
/// read, so this is no `LoadingRegion`, which reads as one block.
private struct Loads: ViewModifier {
    let isLoading: Bool

    func body(content: Content) -> some View { content.saysOnAppear(isLoading ? "Loading the figures" : nil) }
}

/// The figures didn't load, or wait for a connection.
private struct HoldLine: View {
    let words: String
    let isOffline: Bool
    let busy: Bool
    let onRetry: (() -> Void)?
    @ScaledMetric(relativeTo: .subheadline) private var line = TypeRole.secondary.spec.line

    var body: some View {
        HStack(alignment: .top, spacing: Space.s2) {
            // On the words' first line.
            ConceptIconView(isOffline ? .offline : .alert, size: 18, relativeTo: .subheadline).padding(.top, 1)
            FlowLayout(spacing: Space.s4, lineSpacing: Space.s2) {
                Text(verbatim: words).type(.secondary).fixedSize(horizontal: false, vertical: true)
                if !isOffline {
                    // A line's height, so the line sits the same with it or
                    // without it; its 44 points reach over the line's edges.
                    TryAgainButton(size: .sm, variant: .text, onRetry: onRetry, busy: busy)
                        .fixedSize()
                        .frame(height: line)
                        .padding(.leading, -Space.s2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 6)
        .saysOnAppear(words)
    }
}
