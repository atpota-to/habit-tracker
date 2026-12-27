// The landing's board: where CSS would put each cell
// (docs/ios/port/11-screens-home-checkin.md §10.1; `Landing.module.css`).

import CoreGraphics
import Testing
@testable import Tracker

@Suite struct LandingBoardTests {
    private typealias Board = LandingBoardLayout
    private let one = Board.Span(), wide = Board.Span(columns: 2), big = Board.Span(columns: 2, rows: 2)

    private func places(_ spans: [Board.Span], columns: Int) -> [[Int]] {
        Board.slots(spans, columns: columns).map { [$0.row, $0.column] }
    }

    /// The headline two by two with four tiles beside it, two under it, and the
    /// challenge two by two beside those and the last two.
    @Test func theIPadsBoard() {
        #expect(places([big, one, one, one, one, one, one, big, one, one], columns: 4)
            == [[0, 0], [0, 2], [0, 3], [1, 2], [1, 3], [2, 0], [2, 1], [2, 2], [3, 0], [3, 1]])
    }

    /// The headline, Run, two halves, Mood, two halves, the challenge.
    @Test func thePhonesBoard() {
        #expect(places([wide, wide, one, one, wide, one, one, wide], columns: 2)
            == [[0, 0], [1, 0], [2, 0], [2, 1], [3, 0], [4, 0], [4, 1], [5, 0]])
        // One column, at the largest text sizes: nothing is wider than it.
        #expect(places([wide, wide, one, wide], columns: 1) == [[0, 0], [1, 0], [2, 0], [3, 0]])
    }

    /// An iPad's window at 600: two columns, and the big ones a row of their own.
    @Test func aNarrowWindowHalvesIt() {
        let board = Board(columns: 4, leastColumn: 145, gap: 14)
        #expect(board.columns(in: 1116) == 4 && board.columns(in: 680) == 4 && board.columns(in: 536) == 2)
        #expect(Board(columns: 2, gap: 10).columns(in: 200) == 2)
        #expect(places([big, one, one, big, one, one], columns: 2) == [[0, 0], [1, 0], [1, 1], [2, 0], [3, 0], [3, 1]])
        #expect(Board.slots([big], columns: 2)[0].span == Board.Span(columns: 2, rows: 1))
    }

    /// New group's form with what is beside it: a window narrower than both ask
    /// for puts it under the form, never off the page.
    @Test func aFormNeverRunsOffTheWindow() {
        let layout = FormBesideLayout()
        for width in stride(from: CGFloat(300), through: 1300, by: 4) {
            let at = layout.columns(in: width, count: 2)
            #expect(at.wraps == (width < 684))
            #expect((at.wraps ? at.form : at.form + at.gap + at.beside) <= width)
        }
        #expect(layout.columns(in: 536, count: 2) == .init(form: 520, beside: 360, gap: 24, wraps: true))
    }

    @Test func aCellNeverStandsWhereTheLastOneHasPassed() {
        // The hole beside the first stays, as CSS leaves it.
        #expect(places([one, wide, one], columns: 2) == [[0, 0], [1, 0], [2, 0]])
    }

    @Test func rowsAreAsTallAsTheyNeed() {
        let slots = Board.slots([big, one, one, one, one], columns: 4)
        // Nothing asks for more than the least.
        #expect(Board.rowHeights(slots, [300, 100, 100, 100, 100], gap: 14, minRow: 164) == [164, 164])
        // One tile does.
        #expect(Board.rowHeights(slots, [300, 100, 180, 100, 100], gap: 14, minRow: 164) == [180, 164])
        // The headline does: what is short is shared.
        #expect(Board.rowHeights(slots, [414, 100, 180, 100, 100], gap: 14, minRow: 164) == [208, 192])
        #expect(Board.rowHeights([], [], gap: 14, minRow: 164).isEmpty)
    }

    /// The headline's lines come out as even as they can without one more.
    @Test func aBalancedMeasureKeepsItsLines() {
        // Words of 40, 40, 40 and 20 with no space between them, in lines of 10.
        func height(_ width: CGFloat) -> CGFloat {
            var (lines, line) = (1, CGFloat.zero)
            for word in [40, 40, 40, 20] as [CGFloat] {
                if line + word > width, line > 0 { (lines, line) = (lines + 1, 0) }
                line += word
            }
            return CGFloat(lines) * 10
        }
        // Two lines either way: 40 40 40 / 20 becomes 40 40 / 40 20.
        #expect(abs(BalancedLines.narrowest(130, height: height) - 80) <= 0.5)
        // One line stays one, at its own width.
        #expect(abs(BalancedLines.narrowest(300, height: height) - 140) <= 0.5)
        // No word is broken to get there, even where that takes no line more.
        #expect(BalancedLines.narrowest(130, word: 100, height: height) == 100)
        #expect(BalancedLines.narrowest(130, word: 150, height: height) == 130)
        #expect(BalancedLines.stacked("Anything in the  garden?") == "Anything\nin\nthe\ngarden?")
        // A figure held to one line is as high at any width.
        #expect(BalancedLines.narrowest(300, oneLine: 40) { _ in 40 } == 300)
        // No width at all is no measure.
        #expect(BalancedLines.narrowest(.infinity, height: height) == .infinity)
    }
}
