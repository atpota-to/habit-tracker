// The charts' maths (docs/ios/port/10-design-system.md §4.4, §9.3, §9.8,
// §9.11, §13): what `src/ui/charts/*.jsx`, `ProgressBar.jsx`,
// `Progress.jsx`, `Board.module.css` and `AmountInput.jsx#fitLen` work out
// before they draw. Plain numbers in and out; the app's shapes place the
// results and colour them. MiniLine's and TrendLine's points are in the
// web's 0…100 plot (y down), which `ChartPoint.placed(in:)` puts in a view.
//
// A value here is an amount already unscaled. A NaN is read as no value,
// where the web would draw nothing sensible.

import Foundation

/// A point of a drawing, y down.
public struct ChartPoint: Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    /// A point of the 0…100 plot in a view this big.
    public func placed(in size: ChartSize) -> ChartPoint {
        ChartPoint(x: x / 100 * size.width, y: y / 100 * size.height)
    }
}

public struct ChartSize: Sendable, Hashable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

/// `value` held to 0…1; 0 for a NaN.
private func share(_ value: Double) -> Double {
    value.isNaN ? 0 : max(0, min(1, value))
}

/// A day's value, or nil for none; a NaN is none.
private func reading(_ values: [Double?], _ i: Int) -> Double? {
    guard values.indices.contains(i), let v = values[i], !v.isNaN else { return nil }
    return v
}

// MARK: - MiniBars

/// A week of amounts as bars (`charts/MiniBars.jsx`).
public struct MiniBarsGeometry: Sendable, Hashable {
    /// What today still waits for, drawn dashed while today is empty.
    public enum Pending: Sendable, Hashable {
        case none
        /// A half-height outline.
        case half
        /// An amount still to come, in the values' unit; 0 is none.
        case amount(Double)

        /// Whether anything is to come (the web's `pending` being truthy).
        public var isPending: Bool {
            switch self {
            case .half: true
            case .amount(let x): x != 0 && !x.isNaN
            default: false
            }
        }
    }

    /// One day's column, with its height in points.
    public enum Bar: Sendable, Hashable {
        case value(height: Double)
        /// A day with nothing: a short soft stub, never a gap.
        case empty(height: Double)
        /// Today, still to come: a dashed outline.
        case pending(height: Double)

        public var height: Double {
            switch self {
            case .value(let h), .empty(let h), .pending(let h): h
            }
        }
    }

    public static let minimumBar = 8.0
    public static let minimumPending = 10.0
    public static let stub = 4.0

    /// The value a full-height bar stands for.
    public let top: Double
    /// Today's column; the last one unless the caller says.
    public let todayIndex: Int
    /// One a value.
    public let bars: [Bar]

    public init(values: [Double?], todayIndex: Int? = nil, pending: Pending = .none, max limit: Double? = nil, height: Double) {
        let today = todayIndex ?? values.count - 1
        let todayEmpty = (reading(values, today) ?? 0) <= 0
        let waits = todayEmpty && pending.isPending
        var amount: Double?
        if waits, case .amount(let x) = pending { amount = x }
        let top = max(limit ?? 0, values.indices.map { reading(values, $0) ?? 0 }.max() ?? 0, amount ?? 0, 1e-9)
        self.top = top
        self.todayIndex = today
        bars = values.indices.map { i in
            if let v = reading(values, i), v > 0 {
                return .value(height: max(Self.minimumBar, share(v / top) * height))
            }
            guard i == today, waits else { return .empty(height: Self.stub) }
            guard let amount else { return .pending(height: height / 2) }
            return .pending(height: max(Self.minimumPending, share(amount / top) * height))
        }
    }
}

// MARK: - MiniLine

/// Ratings or scores as a line with dots (`charts/MiniLine.jsx`), in the
/// 0…100 plot.
public struct MiniLineGeometry: Sendable, Hashable {
    /// The plot's padding, top and bottom, in hundredths.
    public static let pad = 12.0

    public struct Dot: Sendable, Hashable {
        /// The day it belongs to.
        public var index: Int
        public var point: ChartPoint
        /// The newest value, drawn larger on a check-in card.
        public var isLast: Bool

        public init(index: Int, point: ChartPoint, isLast: Bool) {
            self.index = index
            self.point = point
            self.isLast = isLast
        }
    }

    /// The line, broken where a day has no value. A run of one point draws
    /// only its dot.
    public let runs: [[ChartPoint]]
    /// A dot at every value.
    public let dots: [Dot]
    public let todayIndex: Int
    /// The last day with a value.
    public let lastIndex: Int?
    /// The dashed baseline's y, when there is one.
    public let baselineY: Double?
    /// The hollow circle on today, on the baseline or in the middle: only
    /// while today has no value.
    public let pending: ChartPoint?

    public init(values: [Double?], todayIndex: Int? = nil, min lower: Double = 1, max upper: Double = 5,
                pending: Bool = false, baseline: Double? = nil) {
        let n = values.count
        let today = todayIndex ?? n - 1
        func point(_ i: Int, _ v: Double) -> ChartPoint {
            ChartPoint(x: Self.x(column: i, of: n), y: Self.y(v, min: lower, max: upper))
        }
        let last = values.indices.last { reading(values, $0) != nil }
        var runs: [[ChartPoint]] = []
        var run: [ChartPoint] = []
        var dots: [Dot] = []
        for i in values.indices {
            if let v = reading(values, i) {
                let p = point(i, v)
                run.append(p)
                dots.append(Dot(index: i, point: p, isLast: i == last))
            } else if !run.isEmpty {
                runs.append(run)
                run = []
            }
        }
        if !run.isEmpty { runs.append(run) }
        self.runs = runs
        self.dots = dots
        self.todayIndex = today
        lastIndex = last
        baselineY = baseline.map { Self.y($0, min: lower, max: upper) }
        if pending, n > 0, reading(values, today) == nil {
            self.pending = ChartPoint(x: Self.x(column: today, of: n), y: baselineY ?? 50)
        } else {
            self.pending = nil
        }
    }

    /// The centre of a column.
    public static func x(column i: Int, of n: Int) -> Double {
        (Double(i) + 0.5) / Double(n) * 100
    }

    /// A value's height in the plot, held to the scale; the middle when the
    /// scale is flat.
    public static func y(_ v: Double, min lower: Double, max upper: Double) -> Double {
        let t = upper == lower ? 0.5 : (v - lower) / (upper - lower)
        return pad + (1 - share(t)) * (100 - 2 * pad)
    }
}

// MARK: - TrendLine

/// A measurement as one plain line (`charts/TrendLine.jsx`), in the 0…100
/// plot. Days with no value are skipped, their slots left empty.
public struct TrendLineGeometry: Sendable, Hashable {
    public static let pad = 10.0

    /// A point a value, oldest first.
    public let points: [ChartPoint]
    /// Whether there is a line: one point draws none.
    public var hasLine: Bool { points.count > 1 }

    public init(values: [Double?], min lower: Double? = nil, max upper: Double? = nil) {
        let known = values.indices.compactMap { i in reading(values, i).map { (i, $0) } }
        guard let lo = lower ?? known.map(\.1).min(), let hi = upper ?? known.map(\.1).max() else {
            points = []
            return
        }
        let slots = Double(max(1, values.count - 1))
        points = known.map { i, v in
            let y = hi == lo ? 50 : Self.pad + (1 - (v - lo) / (hi - lo)) * (100 - 2 * Self.pad)
            return ChartPoint(x: Double(i) / slots * 100, y: y)
        }
    }
}

// MARK: - Ring

/// A daily count against its target (`charts/Ring.jsx`).
public enum RingGeometry {
    /// How much of the ring is drawn: 0 to 1, and 0 with no target.
    public static func fraction(value: Double, max limit: Double) -> Double {
        limit > 0 ? share(value / limit) : 0
    }
}

// MARK: - DayBoxes

/// One box of a yes/no streak, or of a project's steps (`todo`).
public enum DayBoxState: Sendable, Hashable, CaseIterable {
    case done, missed, pending, future, todo
}

/// What a row of day boxes counts (`charts/DayBoxes.jsx`).
public struct DayBoxesCounts: Sendable, Hashable {
    public let done: Int
    /// Every box but those still to come.
    public let total: Int
    /// Today's, still to be answered.
    public let pending: Int
    /// A project's steps not done: when there are any, the boxes are steps.
    public let todo: Int

    public init(_ days: [DayBoxState]) {
        func count(_ state: DayBoxState) -> Int { days.filter { $0 == state }.count }
        done = count(.done)
        total = days.count - count(.future)
        pending = count(.pending)
        todo = count(.todo)
    }
}

// MARK: - DashedOutline

/// The dashes of a "still to come" outline (`ui/dashes.js`): a whole number of
/// them round the box, so the last meets the first as the others do.
public enum DashedOutlineGeometry {
    /// The line's weight.
    public static let width = 1.5
    /// How long one dash and its gap run to, and the dash's part of that.
    static let period = 4.6, part = 0.58

    /// How far it is round a box whose corners are `radius` (never past half a side).
    public static func round(width w: Double, height h: Double, radius: Double) -> Double {
        let corner = max(0, min(radius, w / 2, h / 2))
        return 2 * (w + h) - 8 * corner + 2 * .pi * corner
    }

    /// The dash and the gap, along the line's middle; none for a box with no size.
    public static func dashes(width w: Double, height h: Double, radius: Double) -> [Double] {
        let round = round(width: w, height: h, radius: radius)
        guard w > 0, h > 0, round.isFinite else { return [] }
        let one = round / max(4, jsRound(round / period))
        return [one * part, one * (1 - part)]
    }
}

// MARK: - MonthGrid

/// A month as a calendar of days (`charts/MonthGrid.jsx`).
public struct MonthGridModel: Sendable, Hashable {
    public enum DayState: Sendable, Hashable, CaseIterable {
        case done, todayDone, past, today, future
    }

    public struct Day: Sendable, Hashable, Identifiable {
        /// 1 for the 1st.
        public var number: Int
        public var state: DayState
        public var id: Int { number }

        public init(number: Int, state: DayState) {
            self.number = number
            self.state = state
        }
    }

    /// The blank cells before the 1st.
    public let leadingBlanks: Int
    public let days: [Day]

    /// `startWeekday` is the 1st's column, 0 for Monday; `today` is nil for a
    /// month wholly past and 0 for one wholly ahead.
    public init(days count: Int = 30, startWeekday: Int = 0, done: Set<Int> = [], today: Int? = nil) {
        leadingBlanks = ((startWeekday % 7) + 7) % 7
        days = (0 ..< max(0, count)).map { i in
            let d = i + 1
            return Day(number: d, state: Self.state(of: d, done: done.contains(d), today: today))
        }
    }

    static func state(of day: Int, done: Bool, today: Int?) -> DayState {
        if day == today { return done ? .todayDone : .today }
        if done { return .done }
        guard let today else { return .past }
        return day < today ? .past : .future
    }
}

// MARK: - HBar

/// One part of a distribution; `display` is its value as a row prints it
/// ("2h 25m").
public struct HBarSegment: Sendable, Hashable {
    public var title: String
    public var value: Double
    public var display: String?

    public init(title: String, value: Double, display: String? = nil) {
        self.title = title
        self.value = value
        self.display = display
    }
}

/// A distribution in horizontal bars (`charts/HBar.jsx`).
public struct HBarModel: Sendable, Hashable {
    /// The narrowest a segment, or a row's fill over 0, is drawn.
    public static let minimumWidth = 4.0
    /// Between two segments of the stacked bar.
    public static let gap = 2.0

    public let segments: [HBarSegment]
    /// What the shares are of: the caller's total, else the values' sum.
    public let total: Double

    public init(segments: [HBarSegment], total: Double? = nil) {
        self.segments = segments
        self.total = total ?? segments.reduce(0) { $0 + ($1.value.isNaN ? 0 : $1.value) }
    }

    /// Each segment's share in whole percent. They need not add to 100.
    public var shares: [Int] {
        segments.map { x in
            let percent = total > 0 ? jsRound(x.value / total * 100) : 0
            return Int(exactly: percent) ?? 0
        }
    }

    /// Each row's fill against the largest value, 0 to 1; a view draws a
    /// value over 0 at least `minimumWidth` wide.
    public var rowFractions: [Double] {
        let top = max(1e-9, segments.map { $0.value.isNaN ? 0 : $0.value }.max() ?? 0)
        return segments.map { $0.value > 0 ? $0.value / top : 0 }
    }

    /// A segment's shade: the label's mark, mid and soft in turn.
    public static func shade(_ index: Int) -> Int { index % 3 }

    /// The stacked bar's widths in a bar this wide: in proportion to the
    /// values, none under `minimumWidth` (a segment of 0 too), what those
    /// take shared out of the others, as the web's flex row does.
    public func segmentWidths(in width: Double) -> [Double] {
        let weights = segments.map { max(0, $0.value.isNaN ? 0 : $0.value) }
        var widths = [Double](repeating: Self.minimumWidth, count: weights.count)
        var open = Set(weights.indices.filter { weights[$0] > 0 })
        let room = width - Self.gap * Double(max(0, weights.count - 1))
        while !open.isEmpty {
            let left = room - Self.minimumWidth * Double(weights.count - open.count)
            let sum = open.reduce(0) { $0 + weights[$1] }
            let narrow = open.filter { left * weights[$0] / sum < Self.minimumWidth }
            if narrow.isEmpty {
                for i in open { widths[i] = left * weights[i] / sum }
                break
            }
            open.subtract(narrow)
        }
        return widths
    }
}

// MARK: - Progress

/// One segment of a flow's progress.
public enum SegmentState: Sendable, Hashable, CaseIterable {
    case done, current, todo
}

/// One segment a card (`Progress.jsx`).
public struct ProgressSegments: Sendable, Hashable {
    /// At least 1.
    public let total: Int
    /// 1-based, held to 1…total.
    public let current: Int
    /// One a segment. The current one is always `.current`; another is what
    /// `states` says, else done before the current and to come after it.
    public let states: [SegmentState]

    public init(total: Int, current: Int, states given: [SegmentState]? = nil) {
        let n = max(1, total)
        let cur = max(1, min(n, current))
        self.total = n
        self.current = cur
        states = (1 ... n).map { i in
            if i == cur { return .current }
            if let given, given.indices.contains(i - 1) { return given[i - 1] }
            return i < cur ? .done : .todo
        }
    }
}

// MARK: - Board

/// The grid of tiles (`Board.module.css`): as many columns as fit, never
/// fewer than two, and where a tile of one or two columns goes.
public struct BoardColumns: Sendable, Hashable {
    /// The narrowest a column is on a wide board.
    public static let minimumColumn = 220.0
    public static let phoneGap = 10.0
    public static let padGap = 14.0

    public struct Slot: Sendable, Hashable {
        public var row: Int
        public var column: Int
        public var span: Int

        public init(row: Int, column: Int, span: Int) {
            self.row = row
            self.column = column
            self.span = span
        }
    }

    public let count: Int
    public let gap: Double
    /// One column's width.
    public let columnWidth: Double

    public init(width: Double, gap: Double = BoardColumns.phoneGap, minimumColumn: Double = BoardColumns.minimumColumn) {
        let half = (width - gap) / 2
        let narrowest = min(minimumColumn, half)
        // The least width gives two columns; so does a board not measured yet.
        let fit = narrowest > 0 ? ((width + gap) / (narrowest + gap)).rounded(.down) : 2
        count = Int(max(2, fit))
        self.gap = gap
        columnWidth = max(0, (width - gap * Double(count - 1)) / Double(count))
    }

    /// How wide a tile of this many columns is.
    public func width(span: Int) -> Double {
        let n = Double(max(1, min(span, count)))
        return columnWidth * n + gap * (n - 1)
    }

    /// Where each tile goes, in order: a tile that doesn't fit what is left
    /// of a row starts the next, and nothing moves back into the space it
    /// leaves (a grid's `row` flow). A span over the count is the count.
    public func place(spans: [Int]) -> [Slot] {
        var row = 0
        var column = 0
        return spans.map { wanted in
            let span = max(1, min(wanted, count))
            if column + span > count {
                row += 1
                column = 0
            }
            defer { column += span }
            return Slot(row: row, column: column, span: span)
        }
    }
}

// MARK: - AmountFit

/// The size a figure is set at so it fits between the nudges
/// (`AmountInput.jsx#fitLen` and its module's `font-size`).
public enum AmountFit {
    /// A digit's width as a share of the type size.
    static let digitWidth = 0.55

    /// A figure's length in digits: a "." or "," is half of one.
    public static func fitLength(_ text: String) -> Double {
        text.reduce(0) { $0 + ($1 == "." || $1 == "," ? 0.5 : 1) }
    }

    /// The base size, or less when the figure is longer than the slot.
    public static func size(base: Double, slot: Double, text: String) -> Double {
        min(base, slot / (max(fitLength(text), 1) * digitWidth))
    }
}

// MARK: - RouteLine

/// A workout's route (`charts/RouteLine.jsx`): its boxes, its marks and the
/// fit of a projection (`WorkoutRoute.projectRoute`) into the space it has.
public enum RouteLineLayout {
    public enum Size: Sendable, Hashable, CaseIterable {
        /// A row's thumbnail, 64×48.
        case sm
        /// A tile, a feed card.
        case md
        /// A tracker's page.
        case lg
    }

    /// Where a drawing narrower than its box sits.
    public enum Align: Sendable, Hashable {
        case center
        /// Against the trailing edge (the check-in summary's thumbnail).
        case end
    }

    /// viewBox units to points: `x * scale + offsetX`, `y * scale + offsetY`.
    public struct Fit: Sendable, Hashable {
        public var scale: Double
        public var offsetX: Double
        public var offsetY: Double

        public init(scale: Double, offsetX: Double, offsetY: Double) {
            self.scale = scale
            self.offsetX = offsetX
            self.offsetY = offsetY
        }

        public func place(_ p: RouteProjection.Point) -> ChartPoint {
            ChartPoint(x: p.x * scale + offsetX, y: p.y * scale + offsetY)
        }
    }

    public static func height(_ size: Size) -> Double {
        switch size {
        case .sm: 48
        case .md: 88
        case .lg: 180
        }
    }

    /// The box's own width: a `.sm` is as wide as 4:3 makes it, the others
    /// take the width they are given (nil).
    public static func width(_ size: Size) -> Double? {
        size == .sm ? height(.sm) * 4 / 3 : nil
    }

    /// Points at every scale (the web's non-scaling stroke).
    public static func lineWidth(_ size: Size) -> Double {
        switch size {
        case .sm: 2
        case .md: 2.5
        case .lg: 3
        }
    }

    /// The start ring's radius, in viewBox units.
    public static func markRadius(_ size: Size) -> Double {
        switch size {
        case .sm: 3
        case .md: 4
        case .lg: 5.5
        }
    }

    /// Whether the start and the end meet (a loop kept whole), so the end's
    /// dot goes inside the start's ring.
    public static func together(start: RouteProjection.Point?, end: RouteProjection.Point?, radius: Double) -> Bool {
        guard let start, let end else { return false }
        return hypot(start.x - end.x, start.y - end.y) < 2 * radius
    }

    /// The end dot's radius, in viewBox units.
    public static func endRadius(_ radius: Double, together: Bool) -> Double {
        radius * (together ? 0.4 : 0.8)
    }

    /// The viewBox fitted into the box with its aspect kept (SVG's "meet"),
    /// centred, or against the trailing edge. A viewBox with no size has no
    /// scale.
    public static func fit(viewBox: ChartSize, box: ChartSize, align: Align = .center) -> Fit {
        guard viewBox.width > 0, viewBox.height > 0 else { return Fit(scale: 0, offsetX: 0, offsetY: 0) }
        let scale = min(box.width / viewBox.width, box.height / viewBox.height)
        let spare = box.width - viewBox.width * scale
        return Fit(scale: scale, offsetX: align == .end ? spare : spare / 2,
                   offsetY: (box.height - viewBox.height * scale) / 2)
    }
}

// MARK: - ProgressBar

/// A bar toward a goal (`ProgressBar.jsx`), in shares of its width.
public enum ProgressBarGeometry {
    /// The fill, 0 to 1; 0 with nothing to reach.
    public static func fill(value: Double, max limit: Double) -> Double {
        limit > 0 ? share(value / limit) : 0
    }

    /// Where the pace's tick stands, 0 to 1; nil draws none.
    public static func mark(_ m: Double?) -> Double? {
        guard let m, m.isFinite else { return nil }
        return share(m)
    }
}
