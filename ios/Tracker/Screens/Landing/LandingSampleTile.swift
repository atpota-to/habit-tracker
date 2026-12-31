// One tile of the landing's sample week, drawn as the board draws it with
// nothing to open (docs/ios/port/11-screens-home-checkin.md §10.1;
// `Landing.jsx#SampleTile`). One that takes a press (`LandingPlayRules`) is
// one button, named by the press; the reading tile's note is its clock.

import SwiftUI
import TrackerKit

struct LandingSampleTile: View {
    let tile: LandingPlayedTile
    /// A press on it, by its key. Nothing is saved.
    let onPress: (String) -> Void
    /// Who the sample is read by. Nothing in it is measured (its kilometres
    /// are free text), so a visitor's own units would change none of it.
    nonisolated static func viewer(_ locale: Locale) -> UnitsViewer { UnitsViewer(system: .metric, did: nil, locale: locale) }

    @Environment(\.layoutMode) private var layout

    var body: some View {
        let tracker = tile.tracker.tracker, model = tile.model, isPhone = layout == .phone
        let isWide = Self.isWide(model, isPhone: isPhone), isRow = isPhone && model.kind == .bars
        // Half a phone's width has no room for a meta, and a form's figure
        // there stands alone.
        let isHalf = isPhone && !isWide, compact = isHalf ? model.compact : nil
        let meta = isHalf ? "" : isPhone || model.metaShort.isEmpty ? model.meta : model.metaShort
        Tile(
            color: TrackerLabels.colorIdOf(tile.tracker), title: tracker.name, offProfile: tracker.visibility != .public, meta: meta,
            value: compact?.value ?? model.value, unit: compact?.unit ?? model.unit,
            valueSize: isRow ? .xl : model.kind == .boxes ? .lg : model.value.utf16.count > 6 ? .sm : .md,
            note: tile.clock?.text ?? (isPhone ? model.note : model.deskNote ?? model.note),
            caption: compact?.caption ?? model.caption, target: tile.press.map { press in .perform { onPress(press.key) } },
            linkLabel: tile.press?.label, pressed: tile.press?.pressed, noteSpoken: tile.clock?.spoken,
            size: isPhone ? (isWide && !isRow ? .auto : .md) : .lg, span: isWide ? 2 : 1, layout: isRow ? .row : .column
        ) {
            if compact == nil, let chart = model.chart {
                LandingTileChart(chart: chart, isPhone: isPhone, isRow: isRow, hasPlus: tile.press != nil)
            }
        }
        .landingSpan(columns: isWide ? 2 : 1)
    }

    /// A week of bars and a week's line take a phone's whole width.
    static func isWide(_ model: TileModel, isPhone: Bool) -> Bool {
        isPhone && (model.kind == .bars || model.kind == .line)
    }
}

/// The tile's chart, at the size the tile has for it. A phone's names the days
/// under a week; on iPad there is no room for them.
private struct LandingTileChart: View {
    let chart: TileChart
    let isPhone: Bool
    /// The figure is beside the bars, which are taller there.
    let isRow: Bool
    /// A counter's plus beside its ring, where the board draws it. The whole
    /// tile is the button here, so this one is a drawing of it.
    let hasPlus: Bool
    @Environment(\.storeClock) private var clock
    @Environment(\.trackerLabel) private var label

    var body: some View {
        switch chart {
        case .bars(let bars):
            MiniBars(
                values: bars.values, labels: isPhone ? bars.labels : nil, longLabels: bars.longLabels,
                todayIndex: bars.todayIndex, pending: bars.pending, height: isRow ? 72 : 52, label: bars.label,
                format: words(bars.format))
        case .ring(let value, let max, let label):
            let ring = Ring(value: value, max: max, size: isPhone ? 80 : 84, label: label)
            if hasPlus {
                HStack(spacing: Space.s3) {
                    ring.frame(maxWidth: .infinity, alignment: .leading)
                    ConceptIconView(.plus, scales: false)
                        .foregroundStyle(self.label.palette.ink)
                        .frame(width: Size.target, height: Size.target)
                        .background(Palette.surface, in: .circle)
                }
            } else {
                ring
            }
        case .boxes(let days):
            DayBoxes(days: days, size: isPhone ? .sm : .md)
        case .steps(let days, let columns):
            DayBoxes(days: days, columns: columns, size: .sm, noun: "steps")
        case .line(let line):
            MiniLine(
                values: line.values, labels: isPhone ? line.labels : nil, longLabels: line.longLabels,
                todayIndex: line.todayIndex, min: line.min, max: line.max, pending: line.pending, baseline: line.baseline,
                height: isPhone ? 56 : 70, label: line.label)
        case .trend(let values, let format, let label):
            TrendLine(values: values, label: label, format: words(format))
        case .split(let segments, let label):
            HBar(segments: segments, label: label)
        case .session(let when, let rows, _):
            // The sample has no route to draw in the rows' place.
            TileSession(when: when, rows: rows)
        case .quote(let text, let when):
            TileQuote(text: text, when: when)
        }
    }

    private func words(_ format: ChartFormat?) -> @Sendable (Double) -> String {
        let locale = clock.locale
        return { format?.text($0, viewer: LandingSampleTile.viewer(locale), locale: locale) ?? jsNumberString($0) }
    }
}
