// The maths inside the web's chart and layout primitives (10 §9.8, §9.2,
// §9.11, §13), lifted out so a SwiftUI view only draws: src/ui/charts/*.jsx,
// Progress.jsx and Board.module.css. Plain numbers in, plain numbers out.
//
// Each type keeps the JS's own arithmetic, in the JS's order, so its numbers
// are the web's to the last bit (ChartGeometryTests compares them with what
// the web's components render, Fixtures/js-design-charts.json). The values a
// chart is handed are finite; a NaN is carried the way `Math.max` and
// `Math.min` carry it and never crashes.

/// A point of a chart's plot, in the web's SVG view box: `x` and `y` each run
/// from 0 to 100 across the plot, `y` downward. A view scales them by its
/// own width and height.
public struct ChartPoint: Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

// MARK: - MiniBars

/// MiniBars' `pending`: the dashed bar on today while today has no value.
public enum MiniBarsPending: Sendable, Hashable {
    /// No dashed bar.
    case none
    /// A half-height outline (the web's `pending={true}`).
    case half
    /// An amount still to come, in the bars' own units (5.9 km to go draws a
    /// 5.9 high outline).
    case amount(Double)

    /// Whether it asks for a dashed bar at all. An amount of 0 (or NaN) does
    /// not, as the web's `pending={0}` is falsy.
    public var isOn: Bool {
        switch self {
        case .none: false
        case .half: true
        case .amount(let amount): amount != 0 && !amount.isNaN
        }
    }
}

/// What one column of MiniBars draws.
public enum MiniBarsColumn: Sendable, Hashable {
    /// A value: its share of the chart's `top`, 0 to 100.
    case bar(percent: Double)
    /// An empty day (no value, or one at or under 0): a short soft stub,
    /// never a gap.
    case stub
    /// Today, still to come: a dashed outline. `percent` is the amount's
    /// share of `top`; nil is the half-height outline.
    case pending(percent: Double?)
}

/// charts/MiniBars.jsx: a week of amounts as bars, one column per value.
public struct MiniBarsGeometry: Sendable, Hashable {
    /// The least a value's bar stands, in points (`max(8px, …)`).
    public static let minBarHeight = 8.0
    /// The least an amount's dashed outline stands (`max(10px, …)`).
    public static let minPendingHeight = 10.0
    /// A stub's height.
    public static let stubHeight = 4.0
    /// The space between two columns.
    public static let columnGap = 5.0

    /// The value a full-height bar stands for: the largest of `max`, every
    /// value and the pending amount, and never 0.
    public let top: Double
    /// Today's column: `todayIndex`, or the last one.
    public let today: Int
    public let columns: [MiniBarsColumn]

    public init(values: [Double?], todayIndex: Int? = nil, pending: MiniBarsPending = .none, max: Double? = nil) {
        let today = todayIndex ?? values.count - 1
        let todayValue = values.indices.contains(today) ? values[today] : nil
        let todayEmpty = todayValue.map { $0 <= 0 } ?? true
        var pendingValue: Double?
        if todayEmpty, pending.isOn, case .amount(let amount) = pending { pendingValue = amount }

        var top = max ?? 0
        for value in values { top = jsMathMax(top, value ?? 0) }
        top = jsMathMax(jsMathMax(top, pendingValue ?? 0), 1e-9)
        func percent(_ v: Double) -> Double { jsMathMax(0, jsMathMin(100, (v / top) * 100)) }

        self.top = top
        self.today = today
        self.columns = values.enumerated().map { index, value in
            if let value, !(value <= 0) { return .bar(percent: percent(value)) }
            if index == today, pending.isOn { return .pending(percent: pendingValue.map(percent)) }
            return .stub
        }
    }

    /// How tall a column draws in a plot `height` points high.
    public func height(of column: MiniBarsColumn, in height: Double) -> Double {
        switch column {
        case .bar(let percent): Swift.max(Self.minBarHeight, percent / 100 * height)
        case .stub: Self.stubHeight
        case .pending(nil): height / 2
        case .pending(let percent?): Swift.max(Self.minPendingHeight, percent / 100 * height)
        }
    }
}

// MARK: - MiniLine

/// charts/MiniLine.jsx: ratings or scores as a line with dots, one column a
/// day.
public struct MiniLineGeometry: Sendable, Hashable {
    /// The share of the plot's height left clear above and below the scale.
    public static let pad = 12.0

    /// Today's column: `todayIndex`, or the last one.
    public let today: Int
    /// One per value: where its dot sits, nil for a day with no value.
    public let points: [ChartPoint?]
    /// The dots in runs, broken where a day has no value. A run of one is a
    /// dot with no line.
    public let runs: [[ChartPoint]]
    /// The column of the last value, which on a solid or dark tone draws
    /// larger; nil when there is none.
    public let last: Int?
    /// Today's dashed hollow point: only with `pending` and no value today
    /// (or a `todayIndex` outside the columns). It sits on the baseline, or
    /// half way up.
    public let pending: ChartPoint?
    /// Where the dashed reference line runs, when there is a `baseline`.
    public let baselineY: Double?

    public init(
        values: [Double?], todayIndex: Int? = nil, min: Double = 1, max: Double = 5,
        pending: Bool = false, baseline: Double? = nil
    ) {
        let count = values.count
        let today = todayIndex ?? count - 1
        var points: [ChartPoint?] = []
        var runs: [[ChartPoint]] = []
        var run: [ChartPoint] = []
        var last: Int?
        for (index, value) in values.enumerated() {
            guard let value else {
                if !run.isEmpty { runs.append(run) }
                run = []
                points.append(nil)
                continue
            }
            let point = ChartPoint(x: Self.x(index, of: count), y: Self.y(value, min: min, max: max))
            points.append(point)
            run.append(point)
            last = index
        }
        if !run.isEmpty { runs.append(run) }

        let baselineY = baseline.map { Self.y($0, min: min, max: max) }
        let todayHasValue = values.indices.contains(today) && values[today] != nil
        // With no columns there is nowhere to put it: the JS divides by zero
        // here and writes a position no browser reads.
        let showPending = pending && !todayHasValue && count > 0

        self.today = today
        self.points = points
        self.runs = runs
        self.last = last
        self.baselineY = baselineY
        self.pending = showPending ? ChartPoint(x: Self.x(today, of: count), y: baselineY ?? 50) : nil
    }

    /// The runs that draw a line: those of two values or more.
    public var lines: [[ChartPoint]] {
        runs.filter { $0.count > 1 }
    }

    /// The centre of column `index` of `count`: `((i + 0.5) / n) * 100`.
    public static func x(_ index: Int, of count: Int) -> Double {
        ((Double(index) + 0.5) / Double(count)) * 100
    }

    /// Where `value` sits on a `min...max` scale: the top of the scale at
    /// `pad`, the bottom at `100 - pad`, a value outside it held to the
    /// nearer end, and the middle when the scale has no height.
    public static func y(_ value: Double, min: Double, max: Double) -> Double {
        let t = max == min ? 0.5 : (value - min) / (max - min)
        return pad + (1 - jsMathMax(0, jsMathMin(1, t))) * (100 - 2 * pad)
    }
}

// MARK: - TrendLine

/// charts/TrendLine.jsx: a measurement over time as one plain line.
public struct TrendLineGeometry: Sendable, Hashable {
    /// The share of the plot's height left clear above and below the line.
    public static let pad = 10.0

    /// The line's points, one per value that is there. A value keeps the
    /// place its index gives it across the whole list, so days with none at
    /// either end leave their room empty, and the line joins across a gap.
    public let points: [ChartPoint]

    /// `min` and `max` default to the least and greatest value. A value
    /// outside a scale the caller gives is drawn outside the plot: nothing
    /// holds it in, as nothing does on the web.
    public init(values: [Double?], min: Double? = nil, max: Double? = nil) {
        let present = values.enumerated().compactMap { index, value in value.map { (index, $0) } }
        let lo = min ?? present.reduce(Double.infinity) { jsMathMin($0, $1.1) }
        let hi = max ?? present.reduce(-Double.infinity) { jsMathMax($0, $1.1) }
        let n = Double(Swift.max(1, values.count - 1))
        func y(_ v: Double) -> Double {
            hi == lo ? 50 : Self.pad + (1 - (v - lo) / (hi - lo)) * (100 - 2 * Self.pad)
        }
        points = present.map { index, value in ChartPoint(x: (Double(index) / n) * 100, y: y(value)) }
    }

    /// Fewer than two values draw nothing.
    public var drawsLine: Bool {
        points.count > 1
    }
}

// MARK: - Ring

/// charts/Ring.jsx: a count against its target as an arc from 12 o'clock.
public struct RingGeometry: Sendable, Hashable {
    /// The ring is drawn on a box this wide and scaled to its size.
    public static let box = 80.0
    public static let radius = 33.0
    public static let stroke = 8.0
    /// `2 * Math.PI * R`.
    public static let circumference = 2 * Double.pi * radius

    /// How much of the circle the arc covers, 0 to 1: `value / max` held to
    /// that range, and 0 when `max` is not above 0 (or the share is no
    /// number).
    public let fraction: Double

    public init(value: Double, max: Double) {
        let share = max > 0 ? jsMathMax(0, jsMathMin(1, value / max)) : 0
        fraction = share.isNaN ? 0 : share
    }

    /// No arc at all at 0: the track alone.
    public var drawsArc: Bool {
        fraction > 0
    }

    /// A whole circle from 1 up, with no gap where a round cap would meet
    /// itself.
    public var isFull: Bool {
        fraction >= 1
    }

    /// The arc's length along the circle, in the box's units, for a dash
    /// pattern; nil where there is no arc or it is the whole circle.
    public var arcLength: Double? {
        drawsArc && !isFull ? fraction * Self.circumference : nil
    }
}

// MARK: - MonthGrid

/// How one day of a MonthGrid draws.
public enum MonthDayState: String, Sendable, CaseIterable {
    /// A day with an entry.
    case done
    /// Today, with an entry.
    case todayDone = "today-done"
    /// A day gone by with no entry.
    case past
    /// Today, with no entry yet.
    case today
    /// A day still to come.
    case future
}

/// charts/MonthGrid.jsx: a month as a calendar of days.
public struct MonthGridModel: Sendable, Hashable {
    /// Empty cells before the 1st: the column it falls in, 0 for the week's
    /// first day to 6. Any `startWeekday` is taken, negative ones too.
    public let leadingBlanks: Int
    /// The state of each day, the 1st first.
    public let states: [MonthDayState]

    /// - Parameters:
    ///   - days: the days in the month.
    ///   - startWeekday: the column of the 1st (the caller decides which day
    ///     a week starts on).
    ///   - done: the day numbers with an entry.
    ///   - today: today's day number; nil for a month wholly past, 0 for one
    ///     wholly ahead.
    public init(days: Int = 30, startWeekday: Int = 0, done: some Sequence<Int>, today: Int?) {
        let doneSet = Set(done)
        leadingBlanks = ((startWeekday % 7) + 7) % 7
        states = days > 0 ? (1...days).map { Self.state(ofDay: $0, done: doneSet, today: today) } : []
    }

    /// `stateOf(d)`.
    public static func state(ofDay day: Int, done: Set<Int>, today: Int?) -> MonthDayState {
        let isDone = done.contains(day)
        if let today, day == today { return isDone ? .todayDone : .today }
        if isDone { return .done }
        guard let today else { return .past }
        return day < today ? .past : .future
    }
}

// MARK: - HBar

/// charts/HBar.jsx: a distribution, as one stacked bar or as rows.
public struct HBarModel: Sendable, Hashable {
    /// The least a stacked segment is wide, whatever its value.
    public static let minSegmentWidth = 4.0
    /// The least a row's fill is wide, when its value is above 0.
    public static let minRowFill = 4.0
    /// The space between two stacked segments.
    public static let segmentGap = 2.0

    /// What the shares are of: `total`, or the values added up (one that is
    /// no number counting as 0).
    public let sum: Double
    /// Each value as a whole percentage of `sum`, a half going up
    /// (`Math.round`); every one 0 when `sum` is not above 0. They need not
    /// add to 100.
    public let shares: [Double]
    /// Stacked: how the bar's width is shared out, a value under 0 counting
    /// as 0 (`flex-grow`). Every segment still gets `minSegmentWidth`.
    public let weights: [Double]
    /// Rows: each value as a percentage of the largest, 0 for one that is
    /// not above 0.
    public let rowPercents: [Double]

    public init(values: [Double], total: Double? = nil) {
        // `x.value || 0`: a NaN counts as 0.
        let counted = values.map { $0.isNaN ? 0 : $0 }
        let sum = total ?? counted.reduce(0, +)
        let largest = counted.reduce(1e-9) { jsMathMax($0, $1) }
        self.sum = sum
        shares = values.map { sum > 0 ? jsRound(($0 / sum) * 100) : 0 }
        weights = counted.map { jsMathMax(0, $0) }
        rowPercents = values.map { $0 > 0 ? ($0 / largest) * 100 : 0 }
    }

    /// How wide row `index`'s fill draws in a track `width` points wide:
    /// nothing for a value not above 0, else at least `minRowFill`
    /// (`x.value > 0 ? max(4px, …%) : 0`).
    ///
    /// The test is the value's, which its weight keeps, not the
    /// percentage's: a value so far under the largest that its share comes
    /// to 0 still draws the least fill, as on the web.
    public func rowFill(_ index: Int, in width: Double) -> Double {
        guard weights.indices.contains(index), weights[index] > 0 else { return 0 }
        let fill = rowPercents[index] / 100 * width
        return fill > Self.minRowFill ? fill : Self.minRowFill
    }
}

// MARK: - Progress

/// How one segment of the segmented progress bar draws.
public enum ProgressSegmentState: String, Sendable, CaseIterable {
    case done, current, todo
}

/// Progress.jsx: one segment per card of a check-in or step of a flow.
public struct ProgressSegments: Sendable, Hashable {
    /// How many segments: `total`, and never fewer than one.
    public let total: Int
    /// The current segment, counted from 1 and held inside `1...total`.
    public let current: Int
    public let states: [ProgressSegmentState]

    /// - Parameter states: one per segment, for a check-in whose cards were
    ///   not answered in order (a card saved for later stays `todo`). Where
    ///   it has none for a segment, every segment before `current` is done.
    ///   The current segment is always drawn as current.
    public init(total: Int = 1, current: Int = 1, states: [ProgressSegmentState]? = nil) {
        let n = Swift.max(1, total)
        let cur = Swift.max(1, Swift.min(n, current))
        self.total = n
        self.current = cur
        self.states = (1...n).map { position in
            if position == cur { return .current }
            if let states, states.indices.contains(position - 1) { return states[position - 1] }
            return position < cur ? .done : .todo
        }
    }
}

// MARK: - Board

/// Board.module.css: how many columns a board of tiles has and where each
/// tile lands. The web leaves both to a CSS grid
/// (`repeat(auto-fill, minmax(min(220px, 50% - gap / 2), 1fr))`, a wide tile
/// `grid-column: span 2`); this is that grid's arithmetic.
public enum BoardColumns {
    /// The narrowest a column gets on a wide board.
    public static let minColumn = 220.0
    /// The space between tiles on a phone, and on iPad.
    public static let phoneGap = 10.0
    public static let padGap = 14.0

    /// The columns of a board `width` points wide: as many `minColumn`-wide
    /// ones as fit `gap` apart, and never fewer than two (a column may be as
    /// narrow as half the board for that).
    public static func count(width: Double, gap: Double, minColumn: Double = BoardColumns.minColumn) -> Int {
        let column = Swift.min(minColumn, (width - gap) / 2)
        let fit = ((width + gap) / (column + gap)).rounded(.down)
        // A board of no width, or a width that is no finite number (an
        // unbounded proposal), is still two across.
        guard fit.isFinite, fit >= 2 else { return 2 }
        return Int(Swift.min(fit, 1e9))
    }

    /// How wide each of `count` equal columns is.
    public static func columnWidth(width: Double, gap: Double, count: Int) -> Double {
        let n = Double(Swift.max(1, count))
        return (width - gap * (n - 1)) / n
    }

    /// Where each tile lands, in order, as a grid's row-by-row placement
    /// puts them: a tile goes in the next free columns of the row being
    /// filled, or starts the next row when it does not fit, leaving the rest
    /// of that row empty (nothing later goes back to fill it). A span is
    /// held to `1...columns`.
    public static func place(spans: [Int], columns: Int) -> [BoardPlacement] {
        let columns = Swift.max(1, columns)
        var row = 0
        var column = 0
        return spans.map { wanted in
            let span = Swift.max(1, Swift.min(columns, wanted))
            if column + span > columns {
                row += 1
                column = 0
            }
            let placement = BoardPlacement(row: row, column: column, span: span)
            column += span
            if column >= columns {
                row += 1
                column = 0
            }
            return placement
        }
    }

    /// How many rows a placement fills.
    public static func rowCount(_ placements: [BoardPlacement]) -> Int {
        (placements.map(\.row).max() ?? -1) + 1
    }
}

/// Where a tile sits on a board: its row, its first column (both from 0)
/// and how many columns it takes.
public struct BoardPlacement: Sendable, Hashable {
    public var row: Int
    public var column: Int
    public var span: Int

    public init(row: Int, column: Int, span: Int) {
        self.row = row
        self.column = column
        self.span = span
    }
}

// MARK: - DayBoxes

/// One box of a DayBoxes row (charts/DayBoxes.jsx): a day of a yes or no
/// streak, or a step of a project.
///
/// The raw values are the web's words. On the web a word that is none of
/// these draws as `future` yet still counts toward the total; this enum
/// cannot hold one.
public enum DayBoxState: String, Sendable, CaseIterable {
    /// Filled in the label's mark.
    case done
    /// An empty outline.
    case missed
    /// Today, not yet: a dashed outline.
    case pending
    /// A day still to come.
    case future
    /// A step not done yet: a soft filled box.
    case todo
}

/// What a row of day boxes adds up to, for its text.
public struct DayBoxesCounts: Sendable, Hashable {
    public let done: Int
    /// Every box that is not still to come.
    public let total: Int
    public let pending: Int
    public let todo: Int

    public init(days: [DayBoxState]) {
        func count(_ state: DayBoxState) -> Int { days.count { $0 == state } }
        done = count(.done)
        total = days.count - count(.future)
        pending = count(.pending)
        todo = count(.todo)
    }

    /// What is being counted when the caller names nothing: steps when any
    /// box is a step still to do, else days.
    public var noun: String {
        todo > 0 ? "steps" : "days"
    }
}
