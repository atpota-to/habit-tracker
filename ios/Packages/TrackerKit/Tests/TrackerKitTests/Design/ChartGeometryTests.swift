import Foundation
import Testing
import TrackerKit

/// 10 §13 "Geometry and values": the chart and layout maths of §9.8, §9.2
/// and §9.11. Each type's rules as the spec words them, then every row of
/// `js-design-charts.json`: what the web's own components drew for the same
/// numbers (`ios/Tools/trackerkit-data/design-pure.mjs`). A double a
/// component was handed is spelled there as its bits, so a row's input is
/// the web's to the last bit on every platform, and can be NaN, an infinity
/// or -0.
@Suite struct ChartGeometryTests {
    // MARK: MiniBars

    @Test func barsStandAgainstTheLargest() {
        let g = MiniBarsGeometry(values: [8, nil, 0, 3.5, 2])
        #expect(g.top == 8)
        #expect(g.today == 4)
        #expect(g.columns == [.bar(percent: 100), .stub, .stub, .bar(percent: 43.75), .bar(percent: 25)])
        // 56 points high: a bar is its share of that, and never under 8.
        #expect(g.height(of: .bar(percent: 100), in: 56) == 56)
        #expect(g.height(of: .bar(percent: 25), in: 56) == 14)
        #expect(g.height(of: .bar(percent: 5), in: 56) == 8)
        #expect(g.height(of: .stub, in: 56) == 4)
    }

    @Test func todayWaitsAsAHalfOrAnAmount() {
        let week: [Double?] = [6.2, 0, 3.1, 0, 4.8, 0, nil]
        let half = MiniBarsGeometry(values: week, pending: .half)
        #expect(half.columns.last == .pending(percent: nil))
        #expect(half.height(of: .pending(percent: nil), in: 72) == 36)

        // 5.9 still to come against a top of 20.
        let amount = MiniBarsGeometry(values: week, pending: .amount(5.9), max: 20)
        #expect(amount.top == 20)
        let share: Double = (5.9 / 20) * 100
        #expect(amount.columns.last == .pending(percent: share))
        #expect(amount.height(of: .pending(percent: 1), in: 72) == 10)

        // The amount counts toward the top, so the outline can be the tallest.
        #expect(MiniBarsGeometry(values: [3, nil], pending: .amount(6)).top == 6)
        // Today has a value: nothing is pending, and the amount is not counted.
        let logged = MiniBarsGeometry(values: [3, 1], pending: .amount(9))
        #expect(logged.top == 3)
        let third: Double = (1.0 / 3) * 100
        #expect(logged.columns == [.bar(percent: 100), .bar(percent: third)])
        // An amount of 0 asks for nothing, as the web's pending={0}.
        #expect(!MiniBarsPending.amount(0).isOn)
        #expect(MiniBarsPending.half.isOn)
        #expect(MiniBarsGeometry(values: [3, nil], pending: .amount(0)).columns.last == .stub)
    }

    @Test func todayDefaultsToTheLastColumn() {
        #expect(MiniBarsGeometry(values: [1, 2, 3]).today == 2)
        #expect(MiniBarsGeometry(values: [1, 2, 3], todayIndex: 0).today == 0)
        #expect(MiniBarsGeometry(values: []).today == -1)
        #expect(MiniBarsGeometry(values: []).columns.isEmpty)
        // With nothing to stand against the top is still above 0.
        #expect(MiniBarsGeometry(values: [nil, 0]).top == 1e-9)
        let other = MiniBarsGeometry(values: [nil, nil, 4], todayIndex: 0, pending: .half)
        #expect(other.columns == [.pending(percent: nil), .stub, .bar(percent: 100)])
    }

    // MARK: MiniLine

    @Test func aLineSitsInTheMiddleOfEachColumn() {
        let g = MiniLineGeometry(values: [3, nil, 4, 5, nil], pending: true, baseline: 3.3)
        #expect(g.points.map { $0?.x } == [10, nil, 50, 70, nil])
        // 1 to 5, 12 clear above and below: 3 is half way, 5 at the top.
        #expect(g.points.map { $0?.y } == [50, nil, 31, 12, nil])
        #expect(g.runs.map(\.count) == [1, 2])
        #expect(g.lines.count == 1)
        #expect(g.last == 3)
        #expect(g.today == 4)
        #expect(g.baselineY == MiniLineGeometry.y(3.3, min: 1, max: 5))
        #expect(g.pending == ChartPoint(x: 90, y: MiniLineGeometry.y(3.3, min: 1, max: 5)))
    }

    @Test func aValueOffTheScaleIsHeldToItsEnd() {
        #expect(MiniLineGeometry.y(9, min: 1, max: 5) == 12)
        #expect(MiniLineGeometry.y(-4, min: 1, max: 5) == 88)
        #expect(MiniLineGeometry.y(1, min: 1, max: 5) == 88)
        // A scale with no height puts everything half way up.
        #expect(MiniLineGeometry.y(7, min: 4, max: 4) == 50)
    }

    @Test func thePendingPointShowsOnlyWithNoValueToday() {
        #expect(MiniLineGeometry(values: [3, 4], pending: true).pending == nil)
        #expect(MiniLineGeometry(values: [3, nil], pending: false).pending == nil)
        // No baseline: half way up.
        #expect(MiniLineGeometry(values: [3, nil], pending: true).pending == ChartPoint(x: 75, y: 50))
        // A today past the end still shows it, where that column would be.
        #expect(MiniLineGeometry(values: [2], todayIndex: 3, pending: true).pending == ChartPoint(x: 350, y: 50))
        // No columns: nowhere to put it (the JS divides by zero there).
        #expect(MiniLineGeometry(values: [], pending: true).pending == nil)
        #expect(MiniLineGeometry(values: []).last == nil)
    }

    // MARK: TrendLine

    @Test func aTrendKeepsEachValuesOwnPlace() {
        let g = TrendLineGeometry(values: [nil, nil, 72, 71.8, nil])
        // x by the value's own index over the whole list; 10 clear above and below.
        #expect(g.points.map(\.x) == [50, 75])
        #expect(g.points.map(\.y) == [10, 90])
        #expect(g.drawsLine)
    }

    @Test func aFlatOrLoneTrend() {
        #expect(TrendLineGeometry(values: [70, 70, 70]).points.map(\.y) == [50, 50, 50])
        #expect(!TrendLineGeometry(values: [70]).drawsLine)
        #expect(TrendLineGeometry(values: [70]).points == [ChartPoint(x: 0, y: 50)])
        #expect(TrendLineGeometry(values: []).points.isEmpty)
        // A scale the caller gives is not a fence: 15 on 0...10 is above the plot.
        #expect(TrendLineGeometry(values: [5, 15], min: 0, max: 10).points.map(\.y) == [50, -30])
    }

    // MARK: Ring

    @Test func aRingsShareIsHeldBetweenNothingAndAll() {
        #expect(RingGeometry(value: 5, max: 8).fraction == 0.625)
        #expect(RingGeometry(value: 11, max: 8).fraction == 1)
        #expect(RingGeometry(value: -2, max: 8).fraction == 0)
        #expect(RingGeometry(value: 5, max: 0).fraction == 0)
        #expect(RingGeometry(value: 5, max: -1).fraction == 0)
        #expect(RingGeometry(value: .nan, max: 8).fraction == 0)
        #expect(RingGeometry(value: 5, max: .nan).fraction == 0)

        #expect(!RingGeometry(value: 0, max: 8).drawsArc)
        #expect(RingGeometry(value: 8, max: 8).isFull)
        #expect(RingGeometry(value: 8, max: 8).arcLength == nil)
        #expect(RingGeometry(value: 0, max: 8).arcLength == nil)
        #expect(RingGeometry(value: 5, max: 8).arcLength == 0.625 * RingGeometry.circumference)
        #expect(RingGeometry.circumference == 2 * Double.pi * 33)
    }

    // MARK: MonthGrid

    @Test func aMonthsDays() {
        // October 2026 starts on a Thursday (column 3 of a Monday week).
        let g = MonthGridModel(days: 31, startWeekday: 3, done: [7, 2, 4, 18], today: 18)
        #expect(g.leadingBlanks == 3)
        #expect(g.states.count == 31)
        #expect(g.states[0] == .past)          // the 1st, no entry
        #expect(g.states[1] == .done)          // the 2nd
        #expect(g.states[17] == .todayDone)    // the 18th
        #expect(g.states[18] == .future)       // the 19th
        #expect(MonthGridModel(days: 31, done: [2], today: 18).states[17] == .today)
        #expect(MonthDayState.todayDone.rawValue == "today-done")
    }

    @Test func aMonthWhollyPastOrAhead() {
        let past = MonthGridModel(days: 30, done: [3], today: nil)
        #expect(past.states[2] == .done)
        #expect(past.states.filter { $0 == .past }.count == 29)
        let ahead = MonthGridModel(days: 30, done: [3], today: 0)
        #expect(ahead.states[2] == .done)
        #expect(ahead.states.filter { $0 == .future }.count == 29)
        // Any column is taken, from either side of 0...6.
        #expect(MonthGridModel(startWeekday: 7, done: [], today: nil).leadingBlanks == 0)
        #expect(MonthGridModel(startWeekday: -1, done: [], today: nil).leadingBlanks == 6)
        #expect(MonthGridModel(startWeekday: 15, done: [], today: nil).leadingBlanks == 1)
        #expect(MonthGridModel(days: 0, done: [1], today: 1).states.isEmpty)
    }

    // MARK: HBar

    @Test func sharesAreWholePercentages() {
        let reading = HBarModel(values: [145, 75, 30])
        #expect(reading.sum == 250)
        #expect(reading.shares == [58, 30, 12])
        #expect(reading.weights == [145, 75, 30])
        let second: Double = (75.0 / 145) * 100
        let third: Double = (30.0 / 145) * 100
        #expect(reading.rowPercents == [100, second, third])
        // They need not add to 100, and a half goes up.
        #expect(HBarModel(values: [1, 1, 1]).shares == [33, 33, 33])
        #expect(HBarModel(values: [1, 199]).shares == [1, 100])
        #expect(HBarModel(values: [3, 5]).shares == [38, 63])
        // Against a total the caller gives; nothing to share is 0 each.
        #expect(HBarModel(values: [1, 2, 3], total: 12).shares == [8, 17, 25])
        #expect(HBarModel(values: [1, 2, 3], total: 0).shares == [0, 0, 0])
        #expect(HBarModel(values: [0, 0]).shares == [0, 0])
    }

    @Test func aRowsFill() {
        let model = HBarModel(values: [5, 0, -2, 0.01])
        #expect(model.weights == [5, 0, 0, 0.01])
        #expect(model.rowPercents[1] == 0)
        #expect(model.rowPercents[2] == 0)
        #expect(model.rowFill(0, in: 200) == 200)
        #expect(model.rowFill(1, in: 200) == 0)        // nothing for a value not above 0
        #expect(model.rowFill(3, in: 200) == 4)        // at least 4 once it is
        #expect(model.rowFill(9, in: 200) == 0)
        // The test is the value's, not the share's: a value above 0 whose
        // share of the largest comes to 0 still draws the least fill
        // (HBar.jsx writes `max(4px, 0%)` for it).
        let apart = HBarModel(values: [1e-200, 1e200])
        #expect(apart.rowPercents == [0, 100])
        #expect(apart.rowFill(0, in: 200) == 4)
        #expect(apart.rowFill(1, in: 200) == 200)
    }

    // MARK: Progress

    @Test func segmentsBeforeTheCurrentAreDone() {
        let g = ProgressSegments(total: 6, current: 3)
        #expect(g.states == [.done, .done, .current, .todo, .todo, .todo])
        #expect(ProgressSegments(total: 6, current: 9).current == 6)
        #expect(ProgressSegments(total: 6, current: 0).current == 1)
        #expect(ProgressSegments(total: 0, current: 0).states == [.current])
        #expect(ProgressSegments().states == [.current])
    }

    @Test func aCardSavedForLaterStaysToDo() {
        let g = ProgressSegments(total: 6, current: 4, states: [.done, .todo, .done, .done, .todo, .todo])
        #expect(g.states == [.done, .todo, .done, .current, .todo, .todo])
        // The current one is always current; a short list falls back past its end.
        #expect(ProgressSegments(total: 4, current: 3, states: [.todo]).states == [.todo, .done, .current, .todo])
    }

    // MARK: Board

    @Test func aBoardIsNeverFewerThanTwoAcross() {
        // A phone: two columns, 10 apart.
        #expect(BoardColumns.count(width: 358, gap: 10) == 2)
        #expect(BoardColumns.count(width: 200, gap: 10) == 2)
        #expect(BoardColumns.count(width: 0, gap: 10) == 2)
        #expect(BoardColumns.count(width: 449, gap: 10) == 2)
        // From two 220pt columns and a gap on, as many as fit.
        #expect(BoardColumns.count(width: 450, gap: 10) == 2)
        #expect(BoardColumns.count(width: 679, gap: 10) == 2)
        #expect(BoardColumns.count(width: 680, gap: 10) == 3)
        // iPad: 14 apart.
        #expect(BoardColumns.count(width: 687, gap: 14) == 2)
        #expect(BoardColumns.count(width: 688, gap: 14) == 3)
        #expect(BoardColumns.count(width: 921, gap: 14) == 3)
        #expect(BoardColumns.count(width: 922, gap: 14) == 4)
        #expect(BoardColumns.count(width: 1120, gap: 14) == 4)
        #expect(BoardColumns.count(width: 1120, gap: 14, minColumn: 300) == 3)
        // A width that is no finite number (an unbounded proposal) is two across.
        #expect(BoardColumns.count(width: .nan, gap: 14) == 2)
        #expect(BoardColumns.count(width: .infinity, gap: 14) == 2)

        #expect(BoardColumns.columnWidth(width: 358, gap: 10, count: 2) == 174)
        #expect(BoardColumns.columnWidth(width: 1120, gap: 14, count: 4) == 269.5)
    }

    @Test func aWideTileTakesTwoColumns() {
        typealias P = BoardPlacement
        // D5: a wide row, two halves, a wide row.
        #expect(BoardColumns.place(spans: [2, 1, 1, 2], columns: 2) == [
            P(row: 0, column: 0, span: 2), P(row: 1, column: 0, span: 1), P(row: 1, column: 1, span: 1), P(row: 2, column: 0, span: 2),
        ])
        // A wide tile that does not fit starts the next row; the gap stays.
        let three = BoardColumns.place(spans: [1, 1, 2, 1], columns: 3)
        #expect(three == [P(row: 0, column: 0, span: 1), P(row: 0, column: 1, span: 1), P(row: 1, column: 0, span: 2), P(row: 1, column: 2, span: 1)])
        #expect(BoardColumns.rowCount(three) == 2)
        #expect(BoardColumns.place(spans: [1, 2, 1], columns: 2).map(\.row) == [0, 1, 2])
        // A span is held to what the board has.
        #expect(BoardColumns.place(spans: [5, 0], columns: 2) == [P(row: 0, column: 0, span: 2), P(row: 1, column: 0, span: 1)])
        #expect(BoardColumns.place(spans: [], columns: 2).isEmpty)
        #expect(BoardColumns.rowCount([]) == 0)
    }

    // MARK: DayBoxes

    @Test func boxesStillToComeAreNotCounted() {
        let week = DayBoxesCounts(days: [.missed, .done, .done, .done, .done, .done, .pending])
        #expect(week.done == 5)
        #expect(week.total == 7)
        #expect(week.pending == 1)
        #expect(week.noun == "days")
        let early = DayBoxesCounts(days: [.done, .done, .missed, .future, .future])
        #expect(early.done == 2)
        #expect(early.total == 3)
        let project = DayBoxesCounts(days: [.done, .done, .todo, .todo])
        #expect(project.todo == 2)
        #expect(project.noun == "steps")
        #expect(DayBoxState.allCases.map(\.rawValue) == ["done", "missed", "pending", "future", "todo"])
    }

    // MARK: Against the web's components

    private struct Fixture: Decodable {
        var bars: [Bars]
        var line: [Line]
        var trend: [Trend]
        var ring: [Ring]
        var month: [Month]
        var hbar: [HBar]
        var boxes: [Boxes]
        var progress: [Progress]

        /// A double a component was handed, from the 16 hex digits of its
        /// bits: no JSON reader is asked what a decimal means.
        struct Number: Decodable {
            var value: Double

            init(from decoder: any Decoder) throws {
                value = try JSCoreFixture.double(try decoder.singleValueContainer().decode(String.self))
            }
        }

        /// The web's `pending`: `true`, or an amount.
        enum Pending: Decodable {
            case half
            case amount(Double)

            init(from decoder: any Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let flag = try? container.decode(Bool.self) {
                    guard flag else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "pending: false is not written") }
                    self = .half
                } else {
                    self = .amount(try container.decode(Number.self).value)
                }
            }
        }

        struct Point: Decodable { var x: String; var y: String }

        struct Bars: Decodable {
            var values: [Number?]
            var labels: [String]?
            var longLabels: [String]?
            var todayIndex: Int?
            var pending: Pending?
            var max: Number?
            var alt: String
            var cols: [Col]
            var today: Int?
            struct Col: Decodable { var k: String; var pct: String? }
        }

        struct Line: Decodable {
            var values: [Number?]
            var labels: [String]?
            var longLabels: [String]?
            var todayIndex: Int?
            var min: Number?
            var max: Number?
            var pending: Bool?
            var baseline: Number?
            var alt: String
            var dots: [Dot]
            var lines: [String]
            var pendingAt: Point?
            var baselineY: String?
            struct Dot: Decodable { var x: String; var y: String; var last: Bool }
        }

        struct Trend: Decodable {
            var values: [Number?]
            var min: Number?
            var max: Number?
            var alt: String
            var points: String?
        }

        struct Ring: Decodable {
            var value: Number?
            var max: Number?
            var unit: String?
            var alt: String
            var arc: String
            var centre: String
        }

        struct Month: Decodable {
            var monthName: String?
            var days: Int?
            var startWeekday: Int?
            var done: [Int]?
            var today: Int?
            var alt: String
            var lead: Int
            var states: [String]
        }

        struct HBar: Decodable {
            var segments: [Segment]
            var total: Number?
            var alt: String
            var grow: [String]
            var widths: [String?]
            struct Segment: Decodable { var label: String; var value: Number }
        }

        struct Boxes: Decodable {
            var days: [String]
            var noun: String?
            var alt: String
        }

        struct Progress: Decodable {
            var total: Int?
            var current: Int?
            var states: [String]?
            var valueText: String
            var now: Int
            var of: Int
            var drawn: [String]
            var count: String
        }
    }

    private static func load() throws -> Fixture {
        try JSCoreFixture.load("js-design-charts")
    }

    /// A double as the web writes it into the markup.
    private static func js(_ x: Double) -> String {
        jsNumberString(x)
    }

    private static func points(_ run: [ChartPoint]) -> String {
        run.map { "\(js($0.x)),\(js($0.y))" }.joined(separator: " ")
    }

    @Test func miniBarsDrawAndReadAsOnTheWeb() throws {
        var rows = Mismatches()
        for (index, row) in try Self.load().bars.enumerated() {
            let pending: MiniBarsPending = switch row.pending {
            case nil: .none
            case .half?: .half
            case .amount(let amount)?: .amount(amount)
            }
            let values = row.values.map { $0?.value }
            let g = MiniBarsGeometry(values: values, todayIndex: row.todayIndex, pending: pending, max: row.max?.value)
            let what = "bars row \(index) \(values)"
            let drawn = g.columns.map { column -> String in
                switch column {
                case .bar(let percent): "bar \(Self.js(percent))"
                case .stub: "stub"
                case .pending(let percent): "pending \(percent.map(Self.js) ?? "half")"
                }
            }
            let wanted = row.cols.map { col -> String in
                switch col.k {
                case "bar": "bar \(col.pct ?? "?")"
                case "pending": "pending \(col.pct ?? "half")"
                default: col.k
                }
            }
            rows.check(drawn, wanted, "\(what): columns")
            // The letter the web marks as today, where it drew letters.
            if let labels = row.labels {
                rows.check(labels.indices.contains(g.today) ? g.today : -1, row.today ?? -1, "\(what): today")
            }
            let text = A11yText.barsText(values: values, labels: row.labels, longLabels: row.longLabels, today: row.todayIndex,
                                         pending: pending.isOn)
            rows.checkText(text, row.alt, "\(what): text")
        }
        rows.report("MiniBarsGeometry and barsText")
    }

    @Test func miniLineDrawsAndReadsAsOnTheWeb() throws {
        var rows = Mismatches()
        for (index, row) in try Self.load().line.enumerated() {
            let values = row.values.map { $0?.value }
            let g = MiniLineGeometry(values: values, todayIndex: row.todayIndex, min: row.min?.value ?? 1, max: row.max?.value ?? 5,
                                     pending: row.pending ?? false, baseline: row.baseline?.value)
            let what = "line row \(index) \(values)"
            let dots = g.points.enumerated().compactMap { column, point in
                point.map { "\(Self.js($0.x)),\(Self.js($0.y))\(column == g.last ? " last" : "")" }
            }
            rows.check(dots, row.dots.map { "\($0.x),\($0.y)\($0.last ? " last" : "")" }, "\(what): dots")
            rows.check(g.lines.map(Self.points), row.lines, "\(what): lines")
            rows.check(g.pending.map { "\(Self.js($0.x)),\(Self.js($0.y))" }, row.pendingAt.map { "\($0.x),\($0.y)" }, "\(what): pending")
            rows.check(g.baselineY.map(Self.js), row.baselineY, "\(what): baseline")
            let text = A11yText.lineText(values: values, labels: row.labels, longLabels: row.longLabels, today: row.todayIndex,
                                         pending: row.pending ?? false)
            rows.checkText(text, row.alt, "\(what): text")
        }
        rows.report("MiniLineGeometry and lineText")
    }

    @Test func trendLineDrawsAndReadsAsOnTheWeb() throws {
        var rows = Mismatches()
        for (index, row) in try Self.load().trend.enumerated() {
            let values = row.values.map { $0?.value }
            let g = TrendLineGeometry(values: values, min: row.min?.value, max: row.max?.value)
            let what = "trend row \(index) \(values)"
            // With fewer than two values the web draws no line to read back.
            rows.check(g.drawsLine ? Self.points(g.points) : nil, row.points, "\(what): points")
            rows.checkText(A11yText.trendText(values: values), row.alt, "\(what): text")
        }
        rows.report("TrendLineGeometry and trendText")
    }

    @Test func ringDrawsAndReadsAsOnTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().ring {
            // Ring.jsx's defaults: 0 of 1.
            let value = row.value?.value ?? 0
            let max = row.max?.value ?? 1
            let g = RingGeometry(value: value, max: max)
            let what = "ring \(value) of \(max)"
            let arc = if let length = g.arcLength {
                "\(Self.js(length)) \(Self.js(RingGeometry.circumference))"
            } else {
                g.isFull ? "full" : "none"
            }
            rows.check(arc, row.arc, "\(what): arc")
            let centre = A11yText.ringCentre(value: value, max: max)
            rows.checkText(centre.value + centre.of, row.centre, "\(what): centre")
            rows.checkText(A11yText.ringText(value: value, max: max, unit: row.unit), row.alt, "\(what): text")
        }
        rows.report("RingGeometry and ringText")
    }

    @Test func monthGridDrawsAndReadsAsOnTheWeb() throws {
        var rows = Mismatches()
        for (index, row) in try Self.load().month.enumerated() {
            let g = MonthGridModel(days: row.days ?? 30, startWeekday: row.startWeekday ?? 0, done: row.done ?? [], today: row.today)
            let what = "month row \(index)"
            rows.check(g.leadingBlanks, row.lead, "\(what): leading blanks")
            rows.check(g.states.map(\.rawValue), row.states, "\(what): states")
            rows.checkText(A11yText.monthGridText(monthName: row.monthName, done: row.done ?? [], today: row.today), row.alt, "\(what): text")
        }
        rows.report("MonthGridModel and monthGridText")
    }

    @Test func hbarDrawsAndReadsAsOnTheWeb() throws {
        var rows = Mismatches()
        for (index, row) in try Self.load().hbar.enumerated() {
            let values = row.segments.map(\.value.value)
            let total = row.total?.value
            let g = HBarModel(values: values, total: total)
            let what = "hbar row \(index) \(values)"
            rows.check(g.weights.map(Self.js), row.grow, "\(what): weights")
            // A row has a fill when its value is above 0, whatever the share comes to.
            rows.check(zip(values, g.rowPercents).map { $0 > 0 ? Self.js($1) : nil }, row.widths, "\(what): row widths")
            let text = A11yText.hbarText(segments: row.segments.map { (label: $0.label, value: $0.value.value) }, total: total)
            rows.checkText(text, row.alt, "\(what): text")
        }
        rows.report("HBarModel and hbarText")
    }

    @Test func dayBoxesReadAsOnTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().boxes {
            let days = try row.days.map { try #require(DayBoxState(rawValue: $0), "\($0) is no box state") }
            rows.checkText(A11yText.dayBoxesText(days: days, noun: row.noun), row.alt, "boxes \(row.days)")
        }
        rows.report("DayBoxesCounts and dayBoxesText")
    }

    @Test func progressDrawsAndReadsAsOnTheWeb() throws {
        var rows = Mismatches()
        for (index, row) in try Self.load().progress.enumerated() {
            let states = try row.states.map { try $0.map { try #require(ProgressSegmentState(rawValue: $0), "\($0) is no segment state") } }
            let total = row.total ?? 1
            let current = row.current ?? 1
            let g = ProgressSegments(total: total, current: current, states: states)
            let what = "progress row \(index), \(current) of \(total)"
            rows.check(g.states.map(\.rawValue), row.drawn, "\(what): segments")
            rows.check(g.current, row.now, "\(what): current")
            rows.check(g.total, row.of, "\(what): total")
            rows.checkText(A11yText.progressValueText(current: current, total: total), row.valueText, "\(what): value text")
            rows.checkText(A11yText.progressCountText(current: current, total: total), row.count, "\(what): count")
        }
        rows.report("ProgressSegments and progressValueText")
    }
}
