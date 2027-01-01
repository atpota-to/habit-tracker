// The charts' maths (docs/ios/port/10-design-system.md §4.4, §9.3, §9.8,
// §9.11, §13). The AmountFit, ProgressBarGeometry and RouteLineLayout rows
// are the spec's, which Node printed; the bars, lines, grids and boxes are
// what the web's components draw for the same props, read off
// `react-dom/server`'s output of `src/ui/charts/*.jsx`, `Progress.jsx` and
// `Board.module.css`' rule worked out by hand.

import Foundation
import Testing
@testable import TrackerKit

struct ChartGeometryTests {
    private static func close(_ a: Double, _ b: Double, _ tolerance: Double = 1e-9) -> Bool { abs(a - b) <= tolerance }

    private static func points(_ pairs: [(Double, Double)]) -> [ChartPoint] { pairs.map { ChartPoint(x: $0.0, y: $0.1) } }

    private static func near(_ a: [ChartPoint], _ b: [ChartPoint]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { close($0.x, $1.x) && close($0.y, $1.y) }
    }

    // MARK: MiniBars

    /// D5's Run: 5.9 to go tonight, at the 56 default height.
    @Test func barsWithAnAmountToCome() {
        let g = MiniBarsGeometry(values: [5, nil, 4.2, 0, 4.9, nil, nil], pending: .amount(5.9), height: 56)
        #expect(g.top == 5.9)
        #expect(g.todayIndex == 6)
        #expect(g.bars.map { jsToFixed($0.height, 4) } == ["47.4576", "4.0000", "39.8644", "4.0000", "46.5085", "4.0000", "56.0000"])
        #expect(g.bars[1] == .empty(height: 4))
        #expect(g.bars[3] == .empty(height: 4))
        #expect(g.bars[6] == .pending(height: 56))
    }

    @Test func barsPendingHalf() {
        let g = MiniBarsGeometry(values: [8, 7, 0], pending: .half, height: 56)
        #expect(g.top == 8)
        #expect(g.bars == [.value(height: 56), .value(height: 49), .pending(height: 28)])
    }

    /// Today has a value, so nothing is dashed and the amount doesn't scale.
    @Test func barsWithTodayLogged() {
        let g = MiniBarsGeometry(values: [4, 2], pending: .amount(100), height: 40)
        #expect(g.top == 4)
        #expect(g.bars == [.value(height: 40), .value(height: 20)])
    }

    @Test func barMinimums() {
        #expect(MiniBarsGeometry(values: [100, 1], height: 56).bars == [.value(height: 56), .value(height: 8)])
        #expect(MiniBarsGeometry(values: [100, nil], pending: .amount(1), height: 56).bars
            == [.value(height: 56), .pending(height: 10)])
        #expect(MiniBarsGeometry(values: [], height: 56).bars.isEmpty)
        #expect(MiniBarsGeometry(values: [nil, nil], height: 56).top == 1e-9)
        #expect(MiniBarsGeometry(values: [nil, -2], height: 56).bars == [.empty(height: 4), .empty(height: 4)])
    }

    @Test func barsScaleAndToday() {
        let g = MiniBarsGeometry(values: [5, nil, 10], todayIndex: 1, pending: .half, max: 20, height: 100)
        #expect(g.top == 20)
        #expect(g.bars == [.value(height: 25), .pending(height: 50), .value(height: 50)])
        // A smaller max never cuts a bar.
        #expect(MiniBarsGeometry(values: [5, 10], max: 2, height: 100).top == 10)
        // An amount for a today past the week still sets the scale.
        #expect(MiniBarsGeometry(values: [5], todayIndex: 3, pending: .amount(10), height: 100).bars == [.value(height: 50)])
    }

    @Test func nothingToComeIsNotPending() {
        #expect(MiniBarsGeometry(values: [3, nil], pending: .amount(0), height: 56).bars[1] == .empty(height: 4))
        #expect(MiniBarsGeometry(values: [3, nil], pending: .amount(.nan), height: 56).bars[1] == .empty(height: 4))
        #expect(MiniBarsGeometry(values: [3, nil], height: 56).bars[1] == .empty(height: 4))
        #expect(MiniBarsGeometry(values: [3, nil], pending: .amount(-1), height: 56).bars[1] == .pending(height: 10))
    }

    // MARK: MiniLine

    @Test func lineRunsAndDots() {
        let g = MiniLineGeometry(values: [3, 4, nil, 5, nil, 1, nil], pending: true, baseline: 3)
        let x = (0 ..< 7).map { (Double($0) + 0.5) / 7 * 100 }
        #expect(g.runs.count == 3)
        #expect(Self.near(g.runs[0], Self.points([(x[0], 50), (x[1], 31)])))
        #expect(Self.near(g.runs[1], Self.points([(x[3], 12)])))
        #expect(Self.near(g.runs[2], Self.points([(x[5], 88)])))
        #expect(g.dots.map(\.index) == [0, 1, 3, 5])
        #expect(g.dots.map(\.isLast) == [false, false, false, true])
        #expect(g.lastIndex == 5)
        #expect(g.baselineY == 50)
        #expect(g.pending == ChartPoint(x: x[6], y: 50))
    }

    @Test func linePending() {
        // On the baseline, else in the middle.
        #expect(MiniLineGeometry(values: [2, nil], pending: true, baseline: 4).pending?.y == 31)
        #expect(MiniLineGeometry(values: [2, nil], pending: true).pending == ChartPoint(x: 75, y: 50))
        // Not once today has a value (a 0 is one), nor when nothing is pending.
        #expect(MiniLineGeometry(values: [2, 0], min: 0, pending: true).pending == nil)
        #expect(MiniLineGeometry(values: [2, nil]).pending == nil)
        // A today past the end.
        #expect(MiniLineGeometry(values: [2, 3], todayIndex: 2, pending: true).pending == ChartPoint(x: 125, y: 50))
        #expect(MiniLineGeometry(values: [], pending: true).pending == nil)
        #expect(MiniLineGeometry(values: [nil, nil]).lastIndex == nil)
        #expect(MiniLineGeometry(values: [nil, nil]).runs.isEmpty)
    }

    @Test func lineScale() {
        #expect(MiniLineGeometry.y(1, min: 1, max: 5) == 88)
        #expect(MiniLineGeometry.y(5, min: 1, max: 5) == 12)
        #expect(MiniLineGeometry.y(9, min: 1, max: 5) == 12)    // held to the scale
        #expect(MiniLineGeometry.y(-9, min: 1, max: 5) == 88)
        #expect(MiniLineGeometry.y(3, min: 3, max: 3) == 50)    // flat
    }

    // MARK: TrendLine

    @Test func trendPoints() {
        let g = TrendLineGeometry(values: [nil, 72, nil, 71.4, 71.7])
        #expect(Self.near(g.points, Self.points([(25, 10), (75, 90), (100, 50)])))
        #expect(g.hasLine)
        // The caller's scale.
        #expect(Self.near(TrendLineGeometry(values: [5, 10], min: 0, max: 20).points, Self.points([(0, 70), (100, 50)])))
    }

    @Test func trendFlatAndShort() {
        #expect(Self.near(TrendLineGeometry(values: [5, 5, 5]).points, Self.points([(0, 50), (50, 50), (100, 50)])))
        #expect(TrendLineGeometry(values: [5]).points == [ChartPoint(x: 0, y: 50)])
        #expect(!TrendLineGeometry(values: [5]).hasLine)
        #expect(!TrendLineGeometry(values: [nil, 5, nil]).hasLine)
        #expect(TrendLineGeometry(values: []).points.isEmpty)
        #expect(TrendLineGeometry(values: [nil, nil], min: 0, max: 1).points.isEmpty)
    }

    @Test func placedInAView() {
        #expect(ChartPoint(x: 25, y: 50).placed(in: ChartSize(width: 200, height: 34)) == ChartPoint(x: 50, y: 17))
    }

    // MARK: Ring

    @Test(arguments: [(5, 8, 0.625), (0, 8, 0), (9, 8, 1), (8, 8, 1), (-1, 8, 0), (5, 0, 0), (5, -1, 0)] as [(Double, Double, Double)])
    func ring(_ value: Double, _ limit: Double, _ expected: Double) {
        #expect(RingGeometry.fraction(value: value, max: limit) == expected)
    }

    // MARK: DayBoxes

    @Test(arguments: [
        ([.done, .done, .missed, .done, .pending, .future, .future], [3, 5, 1, 0]),
        ([.done, .done, .todo], [2, 3, 0, 1]),
        ([], [0, 0, 0, 0]),
    ] as [([DayBoxState], [Int])])
    func dayBoxes(_ days: [DayBoxState], _ expected: [Int]) {
        let c = DayBoxesCounts(days)
        let counts: [Int] = [c.done, c.total, c.pending, c.todo]
        #expect(counts == expected)
    }

    // MARK: DashedOutline

    /// `ui/dashes.js#dashesFor`'s own answers: a phone's day box, a desktop's, a
    /// bar, a ledger's cell and a rating's circle, inside the line.
    @Test(arguments: [
        ([16.5, 11.5, 3.25], [2.659, 1.925]), ([22.5, 14.5, 4.25], [2.579, 1.868]), ([14.6, 33.9, 5.25], [2.686, 1.945]),
        ([30.5, 30.5, 9.25], [2.676, 1.938]), ([11.5, 11.5, 6.25], [2.619, 1.897]), ([0, 10, 2], []),
    ] as [([Double], [Double])])
    func dashedOutline(_ box: [Double], _ expected: [Double]) {
        let dashes = DashedOutlineGeometry.dashes(width: box[0], height: box[1], radius: box[2])
        #expect(dashes.count == expected.count && zip(dashes, expected).allSatisfy { abs($0 - $1) < 0.0006 })
    }

    // MARK: MonthGrid

    @Test func monthInProgress() {
        let m = MonthGridModel(days: 31, startWeekday: 3, done: [2, 4, 7, 18, 20], today: 18)
        #expect(m.leadingBlanks == 3)
        #expect(m.days.map(\.number) == Array(1 ... 31))
        #expect(m.days[0].state == .past)
        #expect(m.days[1].state == .done)
        #expect(m.days[16].state == .past)
        #expect(m.days[17].state == .todayDone)
        #expect(m.days[18].state == .future)
        #expect(m.days[19].state == .done)      // a day ahead with an entry
        #expect(MonthGridModel(done: [], today: 18).days[17].state == .today)
    }

    @Test func monthPastAndAhead() {
        let past = MonthGridModel(days: 30, done: [1], today: nil)
        #expect(past.days[0].state == .done)
        #expect(past.days.dropFirst().allSatisfy { $0.state == .past })
        #expect(MonthGridModel(days: 30, today: 0).days.allSatisfy { $0.state == .future })
    }

    @Test(arguments: [(0, 0), (6, 6), (7, 0), (-1, 6), (-8, 6), (15, 1)])
    func leadingBlanks(_ weekday: Int, _ blanks: Int) {
        #expect(MonthGridModel(startWeekday: weekday).leadingBlanks == blanks)
    }

    // MARK: HBar

    /// D5's Reading.
    @Test func distribution() {
        let m = HBarModel(segments: [
            HBarSegment(title: "Fiction", value: 145), HBarSegment(title: "Non-fiction", value: 75),
            HBarSegment(title: "Articles", value: 30),
        ])
        #expect(m.total == 250)
        #expect(m.shares == [58, 30, 12])
        #expect(m.rowFractions.map { jsToFixed($0, 6) } == ["1.000000", "0.517241", "0.206897"])
        #expect((0 ..< 5).map(HBarModel.shade) == [0, 1, 2, 0, 1])
    }

    @Test func distributionTotals() {
        let thirds = [1.0, 1, 1].map { HBarSegment(title: "", value: $0) }
        #expect(HBarModel(segments: thirds).shares == [33, 33, 33])
        #expect(HBarModel(segments: thirds, total: 8).shares == [13, 13, 13])   // 12.5 rounds up
        #expect(HBarModel(segments: thirds, total: 0).shares == [0, 0, 0])
        let zeros = HBarModel(segments: [0.0, 0].map { HBarSegment(title: "", value: $0) })
        #expect(zeros.shares == [0, 0])
        #expect(zeros.rowFractions == [0, 0])
        #expect(HBarModel(segments: []).shares.isEmpty)
        #expect(HBarModel(segments: []).segmentWidths(in: 100).isEmpty)
    }

    @Test func segmentWidths() {
        func widths(_ values: [Double], _ width: Double) -> [Double] {
            HBarModel(segments: values.map { HBarSegment(title: "", value: $0) }).segmentWidths(in: width)
        }
        #expect(widths([50, 30, 20], 104) == [50, 30, 20])
        // A thin part keeps 4, taken from the others; so does an empty one.
        #expect(widths([99, 1], 102) == [96, 4])
        #expect(widths([3, 1, 0], 88) == [60, 20, 4])
        #expect(widths([0, 0], 100) == [4, 4])
        // Taking 4 for one part can push the next under it.
        let chained = widths([90, 4.05, 0.1], 100)
        #expect(chained[1] == 4)
        #expect(chained[2] == 4)
        #expect(chained[0] == 88)
        #expect(widths([5, 5], 6) == [4, 4])    // no room: the bar clips
    }

    // MARK: Progress

    @Test func progressSegments() {
        #expect(ProgressSegments(total: 6, current: 3).states == [.done, .done, .current, .todo, .todo, .todo])
        // A card put off stays to come; the current one is always current.
        #expect(ProgressSegments(total: 4, current: 3, states: [.done, .todo, .done, .done]).states == [.done, .todo, .current, .done])
        #expect(ProgressSegments(total: 4, current: 3, states: [.todo]).states == [.todo, .done, .current, .todo])
        let past = ProgressSegments(total: 3, current: 9)
        #expect(past.current == 3)
        #expect(past.states == [.done, .done, .current])
        let empty = ProgressSegments(total: 0, current: 0)
        #expect(empty.total == 1)
        #expect(empty.states == [.current])
    }

    // MARK: Board

    @Test func boardColumns() {
        // Phones: two halves, 10 apart.
        let phone = BoardColumns(width: 358)
        #expect(phone.count == 2)
        #expect(phone.columnWidth == 174)
        #expect(phone.width(span: 2) == 358)
        #expect(BoardColumns(width: 288).count == 2)
        // iPad: as many 220s as fit, 14 apart.
        for (width, count) in [(400.0, 2), (453, 2), (688, 3), (687.9, 2), (922, 4), (921.9, 3), (1120, 4), (1156, 5)] {
            #expect(BoardColumns(width: width, gap: BoardColumns.padGap).count == count, "\(width)")
        }
        #expect(BoardColumns(width: 688, gap: 14).columnWidth == 220)
        #expect(BoardColumns(width: 400, gap: 14).columnWidth == 193)
        let unmeasured = BoardColumns(width: 0)
        #expect(unmeasured.count == 2)
        #expect(unmeasured.columnWidth == 0)
    }

    /// Every width gives at least two, never a column under the narrowest.
    @Test func boardColumnsNeverNarrow() {
        for tenth in stride(from: 100, through: 20000, by: 7) {
            let width = Double(tenth) / 10
            let b = BoardColumns(width: width, gap: 14)
            #expect(b.count >= 2)
            #expect(b.count == 2 || b.columnWidth >= 220 - 1e-9, "\(width)")
            #expect(Self.close(b.width(span: b.count), width, 1e-6) || width < 14, "\(width)")
        }
    }

    @Test func boardPlacement() {
        func slots(_ spans: [Int], _ width: Double, _ gap: Double) -> [String] {
            BoardColumns(width: width, gap: gap).place(spans: spans).map { "\($0.row).\($0.column)x\($0.span)" }
        }
        // D5: the wide Run, then halves, then the wide Mood.
        #expect(slots([2, 1, 1, 2], 358, 10) == ["0.0x2", "1.0x1", "1.1x1", "2.0x2"])
        // A wide tile that doesn't fit leaves the space open, and nothing moves back into it.
        #expect(slots([1, 2, 1, 1], 358, 10) == ["0.0x1", "1.0x2", "2.0x1", "2.1x1"])
        #expect(slots([1, 1, 2, 1], 688, 14) == ["0.0x1", "0.1x1", "1.0x2", "1.2x1"])
        #expect(slots([5, 0], 358, 10) == ["0.0x2", "1.0x1"])
        #expect(slots([], 358, 10).isEmpty)
    }

    // MARK: AmountFit

    @Test(arguments: [
        ("157.4", 4.5), ("10.00", 4.5), ("100.00", 5.5), ("5.9", 2.5), ("8", 1), ("", 0), ("1,5", 2.5),
        ("12345.67", 7.5), ("−3", 2),
    ])
    func fitLength(_ text: String, _ length: Double) {
        #expect(AmountFit.fitLength(text) == length)
    }

    @Test(arguments: [
        (96, 200, "157.4", 80.80808080808081), (96, 200, "10.00", 80.80808080808081),
        (96, 200, "100.00", 66.11570247933884), (96, 200, "5.9", 96), (76, 240, "100.00", 76),
        (76, 300, "157.4", 76), (96, 237.6, "10.00", 96), (96, 290.4, "100.00", 96), (96, 200, "", 96),
    ] as [(Double, Double, String, Double)])
    func fitSize(_ base: Double, _ slot: Double, _ text: String, _ expected: Double) {
        #expect(Self.close(AmountFit.size(base: base, slot: slot, text: text), expected))
    }

    // MARK: RouteLine

    @Test func routeSizes() {
        #expect(RouteLineLayout.Size.allCases.map(RouteLineLayout.height) == [48, 88, 180])
        #expect(RouteLineLayout.Size.allCases.map(RouteLineLayout.width) == [64, nil, nil])
        #expect(RouteLineLayout.Size.allCases.map(RouteLineLayout.lineWidth) == [2, 2.5, 3])
        #expect(RouteLineLayout.Size.allCases.map(RouteLineLayout.markRadius) == [3, 4, 5.5])
    }

    /// The gallery's LOOP at each size, a closed square, then the edges.
    @Test(arguments: [
        (59, 13.8, 52.4, 28.4, 3, false), (143.1, 26.2, 127.7, 60.2, 4, false), (277.5, 45.7, 248.8, 108.9, 5.5, false),
        (37, 93, 37, 93, 4, true),
        (0, 0, 7.9, 0, 4, true), (0, 0, 8, 0, 4, false), (0, 0, 0, 5.9, 3, true), (0, 0, 0, 6, 3, false),
        (0, 0, 6.6, 6.6, 5.5, true),
    ] as [(Double, Double, Double, Double, Double, Bool)])
    func routeMarksMeet(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ radius: Double, _ meet: Bool) {
        let start = RouteProjection.Point(x: x1, y: y1), end = RouteProjection.Point(x: x2, y: y2)
        #expect(RouteLineLayout.together(start: start, end: end, radius: radius) == meet)
        #expect(!RouteLineLayout.together(start: nil, end: end, radius: radius))
        #expect(!RouteLineLayout.together(start: start, end: nil, radius: radius))
    }

    @Test func routeEndDot() {
        #expect(Self.close(RouteLineLayout.endRadius(4, together: true), 1.6))
        #expect(Self.close(RouteLineLayout.endRadius(4, together: false), 3.2))
        #expect(Self.close(RouteLineLayout.endRadius(5.5, together: true), 2.2))
        #expect(Self.close(RouteLineLayout.endRadius(3, together: false), 2.4))
    }

    @Test(arguments: [
        (64, 48, 64, 48, .center, 1, 0, 0), (160, 100, 150, 88, .center, 0.88, 4.6, 0),
        (160, 100, 300, 88, .center, 0.88, 79.6, 0), (160, 100, 100, 88, .center, 0.625, 0, 12.75),
        (320, 180, 358, 180, .center, 1, 19, 0), (320, 180, 300, 180, .center, 0.9375, 0, 5.625),
        (141, 100, 300, 88, .end, 0.88, 175.92, 0), (10, 48, 64, 48, .end, 1, 54, 0),
    ] as [(Double, Double, Double, Double, RouteLineLayout.Align, Double, Double, Double)])
    func routeFit(_ vw: Double, _ vh: Double, _ bw: Double, _ bh: Double, _ align: RouteLineLayout.Align,
                  _ scale: Double, _ x: Double, _ y: Double) {
        let fit = RouteLineLayout.fit(viewBox: ChartSize(width: vw, height: vh), box: ChartSize(width: bw, height: bh), align: align)
        #expect(Self.close(fit.scale, scale))
        #expect(Self.close(fit.offsetX, x))
        #expect(Self.close(fit.offsetY, y))
        // The far corner stays inside the box.
        let corner = fit.place(RouteProjection.Point(x: vw, y: vh))
        #expect(corner.x <= bw + 1e-9 && corner.y <= bh + 1e-9)
    }

    @Test func routeRingOnScreen() {
        let fit = RouteLineLayout.fit(viewBox: ChartSize(width: 160, height: 100), box: ChartSize(width: 150, height: 88))
        #expect(Self.close(RouteLineLayout.markRadius(.md) * fit.scale, 3.52))
        let none = RouteLineLayout.fit(viewBox: ChartSize(width: 0, height: 0), box: ChartSize(width: 150, height: 88))
        #expect(none == RouteLineLayout.Fit(scale: 0, offsetX: 0, offsetY: 0))
    }

    // MARK: ProgressBar

    @Test(arguments: [
        (7, 24, 0.42, 0.2916666666666667, 0.42), (19, 24, 0.7, 0.7916666666666666, 0.7),
        (0, 1, 0, 0, 0), (0, 1, 1, 0, 1), (5, 10, -0.1, 0.5, 0), (5, 10, 1.3, 0.5, 1),
        (5, 10, Double.nan, 0.5, nil), (5, 10, nil, 0.5, nil), (5, 10, Double.infinity, 0.5, nil),
        (30, 20, nil, 1, nil), (5, 0, 0.5, 0, 0.5), (-2, 10, nil, 0, nil), (14.1, 20, 0.6, 0.705, 0.6),
        (1, 3, 1.0 / 3, 0.3333333333333333, 0.3333333333333333),
    ] as [(Double, Double, Double?, Double, Double?)])
    func progressBar(_ value: Double, _ limit: Double, _ mark: Double?, _ fill: Double, _ at: Double?) {
        #expect(Self.close(ProgressBarGeometry.fill(value: value, max: limit), fill, 1e-12))
        let shown = ProgressBarGeometry.mark(mark)
        #expect((shown == nil) == (at == nil))
        if let shown, let at { #expect(Self.close(shown, at, 1e-12)) }
    }
}
