// A form's fields on a check-in's card laid out as the web's grid
// (`src/screens/checkin/Checkin.module.css`, `.wGrid`): how many to a line,
// and which cell goes where.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

struct FormCellsTests {
    typealias Place = FormCells.Place

    @Test func aLineTakesAsManyAsFit() {
        let four = [FormCells.Width.Value](repeating: .one, count: 4)
        func count(_ columns: FormCells.Columns, _ width: CGFloat, _ widths: [FormCells.Width.Value]) -> Int {
            FormCells.count(columns, in: width, spacing: 8, widths: widths)
        }
        #expect(count(.fit(72), 311, four) == 3)
        #expect(count(.fit(72), 312, four) == 4)
        #expect(count(.fit(72), 312, [.one, .one]) == 2, "columns nobody reaches give up their room")
        #expect(count(.fit(72), 312, [.line, .one]) == 4, "a whole line reaches them all")
        #expect(count(.fill(84), 568, four) == 6)
        #expect(count(.fill(132), 568, [.one, .one]) == 4, "or keep it")
        #expect(count(.fit(72), 40, four) == 1)
        #expect(count(.count(2), 40, four) == 2)
    }

    @Test func eachCellFollowsTheLast() {
        #expect(FormCells.places([.line, .one, .one, .one, .one], columns: 3, fillsGaps: false) == [
            Place(line: 0, column: 0, span: 3), Place(line: 1, column: 0, span: 1), Place(line: 1, column: 1, span: 1),
            Place(line: 1, column: 2, span: 1), Place(line: 2, column: 0, span: 1),
        ])
        #expect(FormCells.places([.one, .line, .one], columns: 2, fillsGaps: false) == [
            Place(line: 0, column: 0, span: 1), Place(line: 1, column: 0, span: 2), Place(line: 2, column: 0, span: 1),
        ])
        #expect(FormCells.places([.two], columns: 1, fillsGaps: false) == [Place(line: 0, column: 0, span: 1)])
    }

    @Test func onIPadALaterCellFillsTheGapAWideOneLeft() {
        #expect(FormCells.places([.one, .two, .one, .one], columns: 2, fillsGaps: true) == [
            Place(line: 0, column: 0, span: 1), Place(line: 1, column: 0, span: 2), Place(line: 0, column: 1, span: 1),
            Place(line: 2, column: 0, span: 1),
        ])
    }
}
