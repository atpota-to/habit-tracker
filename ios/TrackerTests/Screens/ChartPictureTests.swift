// A board chart's drawing (docs/ios/port/12-screens-trackers.md §5.7;
// `ChartPicture.jsx`, `Boards.module.css`): the calendar's size and shades, and
// where the goal's line stands. What each chart holds is TrackerKit's.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct ChartPictureTests {
    /// Thirteen weeks whose first is one of every step, and whose last is
    /// logged, today and to come.
    private let calendar: HeatmapColumns = {
        func cell(_ step: Int?, today: Bool = false, future: Bool = false) -> HeatmapCell {
            HeatmapCell(key: "", value: nil, today: today, future: future, step: step)
        }
        let first = [cell(nil), cell(1), cell(2), cell(3), cell(4), cell(nil), cell(nil)]
        let last = [cell(4), cell(nil, today: true)] + (0..<5).map { _ in cell(nil, future: true) }
        return HeatmapColumns(cols: [first] + Array(repeating: Array(repeating: cell(nil), count: 7), count: 11) + [last], top: 4)
    }()

    private func painted(_ drawing: WidgetDrawing, width: CGFloat, _ scheme: ColorScheme = .light) throws -> Painted {
        try Painted(
            ChartPicture(drawing: drawing, words: "", height: 56).frame(width: width, alignment: .leading).trackerLabel(.slate)
                .environment(\.colorScheme, scheme))
    }

    @Test func aCalendarIsAsWideAsItsWeeks() throws {
        let picture = ChartPicture(drawing: .heatmap(calendar), words: "", height: 56)
        let grid = HeatmapGrid(weeks: 13, width: 234)
        let wide = try Measured(picture.frame(width: 346, alignment: .leading)).size, narrow = try Measured(picture.frame(width: 200)).size
        #expect(abs(wide.height - grid.height) < 0.5, "at most 18 points a week")
        #expect(abs(narrow.height - HeatmapGrid(weeks: 13, width: 200).height) < 0.5)
        #expect(try painted(.heatmap(calendar), width: 346).colour(240, 5).a == 0)
    }

    @Test(arguments: [ColorScheme.light, .dark]) func aDaysShade(_ scheme: ColorScheme) throws {
        let chart = try painted(.heatmap(calendar), width: 234, scheme)
        let grid = HeatmapGrid(weeks: 13, width: 234), colors = LabelTokens.colors(.slate), dark = scheme == .dark
        func shade(_ week: Int, _ day: Int) -> RGBA {
            let box = grid.cell(week: week, day: day)
            return chart.colour(box.midX, box.midY)
        }
        func token(_ pair: ThemedColor) -> RGBA { dark ? pair.dark : pair.light }
        let mid = token(colors.mid), mark = token(colors.mark)
        #expect(isNear(shade(0, 1), token(colors.soft), within: 1.5) && isNear(shade(0, 2), mid, within: 1.5))
        let half = RGBA(r: (mid.r + mark.r) / 2, g: (mid.g + mark.g) / 2, b: (mid.b + mark.b) / 2, a: 1)
        #expect(isNear(shade(0, 3), half, within: 2) && isNear(shade(0, 4), mark, within: 1.5))
        #expect(abs(shade(0, 0).a - 0.45) < 0.01, "nothing that day")
        #expect(shade(12, 2).a == 0, "a day to come is an outline")
        // Today's ring stands outside its cell, between it and the next.
        let today = grid.cell(week: 12, day: 1)
        #expect(chart.colour(today.midX, today.maxY + 0.75).a > 0.9 && chart.colour(today.midX, today.maxY + 2.25).a == 0)
    }

    /// Two points in the label's ink, from its share of the way down.
    @Test func theGoalsLine() throws {
        let ink = LabelTokens.colors(.slate).ink.light
        let bars = try painted(.bars(values: [1, 1], max: 10, goalTop: 25, labels: []), width: 200)
        #expect(isNear(bars.colour(3, 15), ink, within: 1.5) && bars.colour(3, 13.5).a == 0 && bars.colour(3, 16.5).a == 0)
        // It starts and ends on a dash, with gaps between.
        #expect(isNear(bars.colour(197, 15), ink, within: 1.5) && bars.colour(8, 15).a == 0)
        let bare = try painted(.bars(values: [1, 1], max: 10, goalTop: nil, labels: []), width: 200)
        #expect(bare.colour(3, 15).a == 0)
    }
}
