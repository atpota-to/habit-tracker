// The charts as drawn (docs/ios/port/10-design-system.md §9.8): their sizes,
// their colours and where their marks stand. The arithmetic behind them is
// TrackerKit's, and its tests'. What VoiceOver reads is PrimitivesTests'.

import Accessibility
import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Suite struct ChartTests {
    private let letters = ["M", "T", "W", "T", "F", "S", "S"]
    private let run: [Double?] = [nil, nil, nil, 8, nil, 6.1, nil]

    private func painted(_ view: some View, width: CGFloat, _ label: TrackerLabel = .brick) throws -> Painted {
        try Painted(view.frame(width: width).trackerLabel(label).environment(\.colorScheme, .light))
    }

    /// Where the middle of a week's column stands, across `width`.
    private func column(_ i: Int, of width: Double, gap: Double) -> Double {
        let bar = (width - 6 * gap) / 7
        return Double(i) * (bar + gap) + bar / 2
    }

    // MARK: The week's

    @Test func miniBars() throws {
        #expect(try Measured(MiniBars(values: run).frame(width: 200)).size.height == 56)
        // The letters are 14 high and 6 under the bars.
        #expect(try Measured(MiniBars(values: run, labels: letters, height: 72).frame(width: 200)).size.height == 92)

        let chart = try painted(MiniBars(values: run, pending: .half, height: 60), width: 210)
        let colors = LabelTokens.colors(.brick)
        let (thursday, friday, saturday, today) = (
            column(3, of: 210, gap: 5), column(4, of: 210, gap: 5), column(5, of: 210, gap: 5), column(6, of: 210, gap: 5))
        #expect(isNear(chart.colour(thursday, 2), colors.mark.light, within: 1.5), "the most is as tall as the chart")
        #expect(isNear(chart.colour(saturday, 40), colors.mark.light, within: 1.5))
        #expect(chart.colour(saturday, 10).a == 0)
        #expect(isNear(chart.colour(friday, 58), colors.soft.light, within: 1.5), "a day with nothing is a stub")
        #expect(chart.colour(friday, 50).a == 0)
        #expect(chart.colour(today, 45).a == 0, "today is an outline")
        #expect(chart.colour(today, 25).a == 0)
        // Between two bars there is nothing.
        #expect(chart.colour((thursday + friday) / 2, 58).a == 0)
    }

    /// At xxxLarge the chart beside an iPad's card, 204 wide, read "SToday".
    @Test(arguments: [DynamicTypeSize.large, .xLarge, .xxLarge, .xxxLarge, .accessibility5])
    func todayNeverMeetsItsNeighbour(_ size: DynamicTypeSize) throws {
        let days = DayLetters(["M", "T", "W", "T", "F", "S", "Today"], today: 6, role: .nano, spacing: 5, tone: .dark)
        // Room for the last word to reach past its column, as it does.
        let painted = try Painted(
            days.dynamicTypeSize(size).frame(width: 204).padding(.horizontal, 20).trackerLabel(.brick).environment(\.colorScheme, .dark))
        let inked = stride(from: 0, to: 244, by: 0.25).map { x in
            stride(from: 0, to: Double(painted.height) / painted.scale, by: 0.25).contains { painted.colour(x, $0).a > 0.5 }
        }
        // The widest clear stretch round where the sixth column ends and the seventh begins.
        let middle = 20 + column(5, of: 204, gap: 5)
        var (clear, widest) = (0.0, 0.0)
        for (i, isInked) in inked.enumerated() where Double(i) / 4 > middle && Double(i) / 4 < 20 + column(6, of: 204, gap: 5) {
            clear = isInked ? 0 : clear + 0.25
            widest = max(widest, clear)
        }
        #expect(widest >= 2, "\(widest)")
    }

    @Test func aWordTooWideForItsColumnAsksForMore() throws {
        let days = DayColumns(spacing: 5) {
            ForEach(0 ..< 7, id: \.self) { i in Color.red.frame(width: i == 6 ? 50 : 10, height: 10) }
        }
        // Half of 10 and half of 50, 3 apart, are a column of 28 and its 5.
        #expect(try Measured(days.fixedSize()).size.width == 7 * 28 + 6 * 5)
        #expect(try Measured(days.frame(width: 120)).size.width == 120)
    }

    @Test func aChartThatFillsIsAsTallAsItIsLet() throws {
        let chart = MiniBars(values: run, fill: true)
        #expect(try Measured(chart.frame(width: 200, height: 160)).size.height == 160)
        let tall = try Painted(chart.frame(width: 210, height: 160).trackerLabel(.brick))
        #expect(tall.colour(column(3, of: 210, gap: 5), 2).a == 1)
        // Its own height is the least it takes.
        #expect(try Measured(chart.frame(width: 200).fixedSize(horizontal: false, vertical: true)).size.height == 56)
    }

    @Test func miniLine() throws {
        #expect(try Measured(MiniLine(values: [1, 5]).frame(width: 200)).size.height == 64)
        #expect(try Measured(MiniLine(values: [1, 5], labels: ["M", "T"]).frame(width: 200)).size.height == 86)

        let mood: [Double?] = [3, 3, nil, 3, 3, 3, nil]
        let geometry = MiniLineGeometry(values: mood, pending: true)
        func at(_ i: Int) -> ChartPoint {
            geometry.dots.first { $0.index == i }!.point.placed(in: ChartSize(width: 210, height: 64))
        }
        let tint = try painted(MiniLine(values: mood, pending: true), width: 210)
        let mark = LabelTokens.colors(.brick).mark.light
        #expect(isNear(tint.colour(at(0).x, at(0).y), mark, within: 1.5))
        #expect(isNear(tint.colour((at(0).x + at(1).x) / 2, at(0).y), mark, within: 1.5), "a line between two days")
        #expect(tint.colour((at(1).x + at(3).x) / 2, at(0).y).a == 0, "and none over a missed one")
        // Today waits in a ring of 13, filled with the tile's own tint.
        let today = try #require(geometry.pending).placed(in: ChartSize(width: 210, height: 64))
        #expect(isNear(tint.colour(today.x, today.y), LabelTokens.colors(.brick).tint.light, within: 1.5))
        #expect(tint.colour(today.x, today.y - 7.5).a == 0)

        // On the check-in the newest score is larger, in its ink.
        let dark = try painted(MiniLine(values: mood, tone: .dark), width: 210)
        #expect(isNear(dark.colour(at(5).x, at(5).y - 5), NeutralTokens.checkinInk.light, within: 1.5))
        #expect(isNear(dark.colour(at(4).x, at(4).y), LabelTokens.colors(.brick).bright.light, within: 1.5))
    }

    /// The letters are drawn whole, and never make a chart wider.
    @Test func dayLetters() throws {
        let words = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Today"]
        let chart = MiniLine(values: [3, 4, 2, 3, 4, 4, nil], labels: words)
        #expect(try Measured(chart, in: CGSize(width: 90, height: 200)).size.width == 90)
        #expect(try Measured(chart.environment(\.dynamicTypeSize, .accessibility5), in: CGSize(width: 90, height: 200)).size.width == 90)
    }

    // MARK: Days

    @Test func dayBoxes() throws {
        let days: [DayBoxState] = [.done, .missed, .todo, .pending, .future]
        #expect(try Measured(DayBoxes(days: days).frame(width: 200)).size.height == 16)
        #expect(try Measured(DayBoxes(days: Array(repeating: .done, count: 14), size: .sm).frame(width: 200)).size.height == 30)
        #expect(try Measured(DayBoxes(days: Array(repeating: .done, count: 15)).frame(width: 200)).size.height == 58)

        let boxes = try painted(DayBoxes(days: days), width: 210, .moss)
        let colors = LabelTokens.colors(.moss)
        #expect(isNear(boxes.colour(column(0, of: 210, gap: 5), 8), colors.mark.light, within: 1.5))
        #expect(isNear(boxes.colour(column(2, of: 210, gap: 5), 8), colors.soft.light, within: 1.5))
        for i in [1, 3, 4] { #expect(boxes.colour(column(i, of: 210, gap: 5), 8).a == 0, "an outline") }
        let missed = Contrast.composite(.missLine, label: .moss, theme: .light)
        #expect(isNear(boxes.colour(column(1, of: 210, gap: 5), 1), missed, within: 1.5))
        // The two columns nobody filled keep their room.
        #expect(boxes.colour(column(5, of: 210, gap: 5), 8).a == 0)
        #expect(boxes.width == 210 * 4)
    }

    @Test func monthGrid() throws {
        // October 2026 starts on a Thursday: 3 blanks and 31 days are 5 weeks.
        let october = MonthGrid(days: 31, startWeekday: 3, done: [1, 18], today: 18)
        #expect(try Measured(october.frame(width: 252)).size.height == 174)
        #expect(try Measured(MonthGrid(days: 31, startWeekday: 3, done: [], today: 0, weekdays: letters, size: .sm).frame(width: 252))
            .size.height == 171)
        let grid = try painted(october, width: 252)
        let colors = LabelTokens.colors(.brick)
        func corner(_ day: Int) -> (x: Double, y: Double) {
            let cell = day + 2
            return (column(cell % 7, of: 252, gap: 6) - 11, Double(cell / 7) * 36 + 15)
        }
        #expect(grid.colour(column(0, of: 252, gap: 6), 15).a == 0, "before the 1st")
        #expect(isNear(grid.colour(corner(1).x, corner(1).y), colors.solid.light, within: 1.5))
        #expect(isNear(grid.colour(corner(2).x, corner(2).y), NeutralTokens.sunken.light, within: 1.5))
        #expect(isNear(grid.colour(corner(18).x, corner(18).y), colors.solid.light, within: 1.5))
        #expect(isNear(grid.colour(corner(18).x + 11, corner(18).y - 18), NeutralTokens.ink.light, within: 1.5), "today’s ring")
        #expect(grid.colour(corner(25).x, corner(25).y).a == 0, "still ahead")
    }

    // MARK: Shares

    @Test func ring() throws {
        #expect(try Measured(Ring(value: 5, max: 8)).size == CGSize(width: Size.ring, height: Size.ring))
        #expect(try Measured(Ring(value: 5, max: 8, size: 80).environment(\.dynamicTypeSize, .accessibility5)).size.width == 80)
        // Offered less it gives way, down to half.
        #expect(try Measured(Ring(value: 5, max: 8, size: 80).frame(width: 60)).size == CGSize(width: 60, height: 60))
        let (mark, soft) = (LabelTokens.colors(.slate).mark.light, LabelTokens.colors(.slate).soft.light)
        // In a box of 80 the line's middle is 33 from the centre.
        let half = try painted(Ring(value: 4, max: 8, size: 80), width: 80, .slate)
        #expect(isNear(half.colour(73, 40), mark, within: 1.5), "half of it, clockwise from the top")
        #expect(isNear(half.colour(7, 40), soft, within: 1.5))
        let none = try painted(Ring(value: 0, max: 8, size: 80), width: 80, .slate)
        #expect(isNear(none.colour(40, 7), soft, within: 1.5), "nothing is no dot at the top")
        let over = try painted(Ring(value: 12, max: 8, size: 80), width: 80, .slate)
        #expect(isNear(over.colour(7, 40), mark, within: 1.5))
    }

    @Test func trendLine() throws {
        #expect(try Measured(TrendLine(values: [72, 71]).frame(width: 200)).size.height == 34)
        let flat = try painted(TrendLine(values: [5, 5, 5], min: 0, max: 10), width: 200)
        #expect(isNear(flat.colour(100, 17), LabelTokens.colors(.brick).mark.light, within: 1.5))
        #expect(flat.colour(100, 13).a == 0)
        // On a ground of its own, since a picture of nothing is no picture.
        let one = try painted(TrendLine(values: [5]).background(Palette.canvas), width: 200)
        for x in stride(from: 0.0, to: 200, by: 2) {
            #expect(isNear(one.colour(x, 17), NeutralTokens.canvas.light, within: 1.5), "one point is no line")
        }
    }

    @Test func hBar() throws {
        let segments: [HBarSegment] = [.init(title: "Fiction", value: 50), .init(title: "Other", value: 30), .init(title: "Rest", value: 20)]
        let bar = try painted(HBar(segments: segments), width: 200, .mustard)
        let colors = LabelTokens.colors(.mustard)
        #expect(bar.height == 12 * 4)
        #expect(isNear(bar.colour(50, 6), colors.mark.light, within: 1.5))
        #expect(isNear(bar.colour(130, 6), colors.mid.light, within: 1.5))
        #expect(isNear(bar.colour(185, 6), colors.soft.light, within: 1.5))
        // The rows: a part's bar is measured against the largest.
        let rows = HBar(segments: segments, layout: .rows)
        #expect(try Measured(rows.frame(width: 300)).size.height == 80)
        #expect(try Measured(rows, in: CGSize(width: 300, height: 400)).size.width == 300)
    }

    @Test func progressBar() throws {
        let bar = try painted(ProgressBar(value: 5, max: 20), width: 200)
        let colors = LabelTokens.colors(.brick)
        #expect(bar.height == 10 * 4)
        #expect(isNear(bar.colour(25, 5), colors.solid.light, within: 1.5))
        #expect(isNear(bar.colour(49, 5), colors.solid.light, within: 1.5))
        #expect(isNear(bar.colour(51, 5), colors.tint.light, within: 1.5))
        #expect(try Measured(ProgressBar(value: 5, max: 20, size: .sm).frame(width: 200)).size.height == 8)
        #expect(isNear(try painted(ProgressBar(value: 0, max: 20), width: 200).colour(4, 5), colors.tint.light, within: 1.5))
        #expect(isNear(try painted(ProgressBar(value: 30, max: 20), width: 200).colour(196, 5), colors.solid.light, within: 1.5))

        // The pace's tick reaches 4 past the bar, in a ring of the ground.
        let marked = try Painted(
            ProgressBar(value: 5, max: 20, tone: .tint, mark: 0.5).frame(width: 200).padding(10)
                .trackerLabel(.brick).environment(\.colorScheme, .light))
        #expect(isNear(marked.colour(110, 15), colors.inkDeep.light, within: 1.5))
        #expect(isNear(marked.colour(110, 6.6), colors.inkDeep.light, within: 1.5))
        #expect(isNear(marked.colour(111.6, 15), colors.tint.light, within: 1.5))
        #expect(isNear(marked.colour(115, 15), colors.soft.light, within: 1.5))
        #expect(marked.colour(110, 3).a == 0)
    }

    /// The fill's shape is what moves, and its ring with it.
    @Test func barFill() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 10)
        #expect(BarFill(fraction: 0, radius: 5).path(in: rect).isEmpty)
        #expect(BarFill(fraction: 0, radius: 5, least: 4).path(in: rect).isEmpty)
        #expect(BarFill(fraction: 0.005, radius: 5, least: 4).path(in: rect).boundingRect.width == 4)
        #expect(BarFill(fraction: 0.25, radius: 5).path(in: rect).boundingRect.width == 50)
        #expect(BarFill(fraction: 0.25, radius: 5).inset(by: 1).path(in: rect).boundingRect == CGRect(x: 1, y: 1, width: 48, height: 8))
        var moving = BarFill(fraction: 0, radius: 5)
        moving.animatableData = 0.5
        #expect(moving.path(in: rect).boundingRect.width == 100)
    }

    // MARK: A route

    @Test func routeLine() throws {
        let points = [CGPoint(x: 10, y: 50), CGPoint(x: 80, y: 10), CGPoint(x: 150, y: 50)]
        let box = CGSize(width: 160, height: 100)
        func route(_ size: RouteLine.Size, end: CGPoint? = CGPoint(x: 150, y: 50)) -> RouteLine {
            RouteLine(points: points, start: points[0], end: end, viewBox: box, label: nil, size: size, color: .moss)
        }
        #expect(try Measured(route(.sm)).size == CGSize(width: 64, height: 48))
        #expect(try Measured(route(.md).frame(width: 300)).size == CGSize(width: 300, height: 88))
        #expect(try Measured(route(.lg).frame(width: 300)).size == CGSize(width: 300, height: 180))

        // 320 by 180 holds a box of 160 by 100 at 1.8: 16 either side.
        let line = try Painted(
            route(.lg).frame(width: 320).environment(\.colorScheme, .light).environment(\.routeHole, .surface))
        let mark = LabelTokens.colors(.moss).mark.light
        #expect(isNear(line.colour(16 + 80 * 1.8, 10 * 1.8), mark, within: 1.5), "through its points")
        #expect(isNear(line.colour(16 + 150 * 1.8, 50 * 1.8), mark, within: 1.5), "a dot at its end")
        #expect(isNear(line.colour(16 + 10 * 1.8, 50 * 1.8), NeutralTokens.surface.light, within: 1.5), "a hole at its start")

        // One that ends where it starts has its dot inside the ring.
        let loop = try Painted(
            route(.lg, end: points[0]).frame(width: 320).environment(\.colorScheme, .light).environment(\.routeHole, .surface))
        #expect(isNear(loop.colour(16 + 10 * 1.8, 50 * 1.8), mark, within: 1.5))
        let ring = RouteLineLayout.markRadius(.lg) * 1.8
        #expect(isNear(loop.colour(16 + 10 * 1.8 - ring * 0.65, 50 * 1.8), NeutralTokens.surface.light, within: 3))
    }

    /// The same line in a wider box, from its middle or its far edge.
    @Test func routeFrame() {
        let rect = CGRect(x: 0, y: 0, width: 300, height: 100)
        let middle = RouteFrame(viewBox: CGSize(width: 100, height: 100))
        #expect(middle.place(CGPoint(x: 0, y: 0), in: rect) == CGPoint(x: 100, y: 0))
        #expect(RouteFrame(viewBox: CGSize(width: 100, height: 100), align: .end).place(.zero, in: rect) == CGPoint(x: 200, y: 0))
        #expect(middle.scale(in: rect) == 1)
        #expect(RoutePath(points: [.zero], frame: middle).path(in: rect).isEmpty)
    }

    // MARK: Heard

    @Test func daysHaveNamesOfTheirOwn() {
        let long = ["Monday", "Tuesday"]
        #expect(ChartGraph.dayNames(2, labels: ["M", "T"], longLabels: long) == long)
        #expect(ChartGraph.dayNames(2, labels: ["M", "T"], longLabels: nil) == ["M", "T"])
        #expect(ChartGraph.dayNames(7, labels: letters, longLabels: nil).first == "Day 1", "two Tuesdays would be one")
        #expect(ChartGraph.dayNames(3, labels: nil, longLabels: long) == ["Monday", "Tuesday", "Day 3"])
        #expect(ChartGraph.range(5, 5) == 5...6)
        #expect(ChartGraph.range(.nan, 5) == 0...1)
    }

    /// VoiceOver may ask for the graph, and for its values' words, off the main
    /// actor.
    @Test func graphs() async {
        let week = ChartGraph(
            summary: "Three days", across: "Day", positions: .names(["Monday", "Tuesday"]),
            points: [.init(index: 0, value: 4), .init(index: 1, value: 0, words: "Rest")], range: 0...8, isLine: false,
            format: { "\(jsNumberString($0)) km" })
        let month = ChartGraph(
            summary: "A month", across: "Entry", positions: .count(12), points: [.init(index: 11, value: 71.4)],
            range: 71...72, isLine: true, format: { jsNumberString($0) })
        let heard = Task.detached {
            let days = week.makeChartDescriptor()
            #expect(days.summary == "Three days")
            #expect((days.xAxis as? AXCategoricalDataAxisDescriptor)?.categoryOrder == ["Monday", "Tuesday"])
            #expect(days.yAxis?.valueDescriptionProvider(4) == "4 km")
            #expect(days.series.first?.isContinuous == false)
            #expect(days.series.first?.dataPoints.map(\.label) == [nil, "Rest"])
            let entries = month.makeChartDescriptor()
            #expect((entries.xAxis as? AXNumericDataAxisDescriptor)?.range == 1...12)
            #expect(entries.series.first?.dataPoints.first?.xValue.__number == 12)
            week.updateChartDescriptor(entries)
            #expect(entries.summary == "Three days")
        }
        await heard.value
    }
}
