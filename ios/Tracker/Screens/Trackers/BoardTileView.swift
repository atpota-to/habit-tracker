// One tracker on the board (docs/ios/port/12-screens-trackers.md §4.4;
// `BoardTile.jsx`): a tile on its colour's tint, with the one chart that suits
// what it tracks. On a phone it opens the tracker's page; beside the inspector it
// is selected. `BoardTiles.tileModel` picks the figure and the chart, and
// `BoardTileLook` how they are laid out here.

import SwiftUI
import TrackerKit

struct BoardTileView: View {
    let tracker: TrackerRef
    let model: TileModel
    var selected = false
    /// Shows it in the panel beside the board; nil where there is none, and the
    /// tile opens the page.
    var onSelect: (() -> Void)?
    /// A preview of it is only looked at.
    var isLive = true
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let look = BoardTileLook(model, phone: layout == .phone), name = tracker.nameWord(or: "Untitled")
        Tile(
            color: TrackerLabels.colorIdOf(tracker), title: name, offProfile: TrackerPage.visibilityOf(tracker).kind == .offProfile,
            meta: look.meta, value: look.value, unit: look.unit, valueSize: look.valueSize, note: look.note, caption: look.caption,
            action: isLive ? step : nil, target: isLive ? target : nil, linkLabel: onSelect == nil ? nil : "\(name). Show in the panel",
            selected: selected, size: look.size, span: look.span, layout: look.layout
        ) {
            if let chart = look.chart { TileChartView(chart: chart, barsHeight: look.barsHeight) }
        }
        .showsTracker(tracker)
    }

    private var route: AppRoute { .tracker(uri: tracker.uri, suffix: nil) }

    private var target: ActionTarget {
        if let onSelect { .perform(onSelect) } else { .navigate(route) }
    }

    /// A counter's plus.
    private var step: TileAction? {
        guard let action = model.action else { return nil }
        return TileAction(label: action.label, icon: .plus) {
            let stored = toStored(action.step, scale: tracker.tracker.effectiveScale) ?? 0
            store.stepCounter(tracker, delta: stored == 0 ? 1 : stored)
        }
    }
}

/// A tile's chart. The day letters are a phone's: on iPad the chart's own words
/// still name each day.
private struct TileChartView: View {
    let chart: TileChart
    let barsHeight: Double
    @Environment(\.layoutMode) private var layout
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    private var isPhone: Bool { layout == .phone }

    var body: some View {
        switch chart {
        case .bars(let c):
            MiniBars(
                values: c.values, labels: isPhone ? c.labels : nil, longLabels: c.longLabels, todayIndex: c.todayIndex, pending: c.pending,
                height: barsHeight, label: c.label, format: said(c.format))
        case .ring(let value, let max, let label): Ring(value: value, max: max, size: isPhone ? 80 : 84, label: label)
        case .boxes(let days): DayBoxes(days: days, size: isPhone ? .sm : .md)
        case .steps(let steps, let columns): DayBoxes(days: steps, columns: columns, size: .sm, noun: "steps")
        case .line(let c):
            MiniLine(
                values: c.values, labels: isPhone ? c.labels : nil, longLabels: c.longLabels, todayIndex: c.todayIndex, min: c.min, max: c.max,
                pending: c.pending, baseline: c.baseline, height: isPhone ? 56 : 70, label: c.label)
        case .trend(let values, let format, let label): TrendLine(values: values, label: label, format: said(format))
        case .split(let segments, let label): HBar(segments: segments, label: label)
        case .session(let when, let rows, let route):
            // A workout that keeps its routes draws the newest one.
            if let route {
                RouteFigureView(polyline: route.polyline, label: route.label, size: .md, tone: .tint)
            } else {
                TileSession(when: when, rows: rows)
            }
        case .quote(let text, let when): TileQuote(text: text, when: when)
        }
    }

    /// How a day's amount is said, in the reader's units.
    private func said(_ format: ChartFormat?) -> @Sendable (Double) -> String {
        guard let format else { return { jsNumberString($0) } }
        let viewer = store.unitsViewer, locale = clock.locale
        return { format.text($0, viewer: viewer, locale: locale) }
    }
}

/// The tile a held row lifts. It is worked out here, so only once it is held.
/// The system draws it in a host of its own, which has nothing of the app's
/// environment: what the tile reads is handed to it.
struct BoardTilePreview: View {
    let tracker: TrackerRef
    let now: Date
    let trackers: TrackersViewModel

    var body: some View {
        let model = trackers.tile(trackers.facts(tracker, now: now), now: now), clock = trackers.clock
        BoardTileView(tracker: tracker, model: model, isLive: false)
            .frame(width: BoardTileLook(model, phone: true).span > 1 ? 340 : 200)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutMode, .phone)
            .environment(trackers.router)
            .environment(trackers.store)
            .environment(\.storeClock, clock)
            .environment(\.locale, clock.locale)
            .environment(\.timeZone, clock.cal.timeZone)
    }
}
