// Choosing (docs/ios/port/10-design-system.md §9.4): how the rows share their
// room, what a press adds or takes, and the sizes and colours as drawn. What
// VoiceOver and the keyboard get is PrimitivesTests'.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@Suite struct SegmentLayoutTests {
    /// Equal segments share the width, whatever their words.
    @Test func equalSegments() {
        let layout = SegmentLayout(gap: 4, fills: true)
        #expect(layout.widths(natural: [40, 90, 60], offered: 308) == [100, 100, 100])
        #expect(layout.widths(natural: [40, 90, 60], offered: 98) == [30, 30, 30])
        #expect(layout.widths(natural: [40, 90, 60], offered: nil) == [90, 90, 90])
        #expect(layout.widths(natural: [40, 90, 60], offered: .infinity) == [90, 90, 90])
    }

    /// Ones that size to their words do so while there is room, and then only
    /// the widest give way.
    @Test func segmentsOfTheirOwnWidth() {
        let layout = SegmentLayout(gap: 4, fills: false)
        #expect(layout.widths(natural: [40, 90, 60], offered: 400) == [40, 90, 60])
        #expect(layout.widths(natural: [40, 90, 60], offered: 198) == [40, 90, 60])
        #expect(layout.widths(natural: [40, 90, 60], offered: 168) == [40, 60, 60])
        #expect(layout.widths(natural: [40, 90, 60], offered: nil) == [40, 90, 60])
    }

    @Test func whatIsMissingComesFromTheWidest() {
        #expect(SegmentLayout.squeezed([40, 90, 60], into: 190) == [40, 90, 60])
        #expect(SegmentLayout.squeezed([40, 90, 60], into: 150) == [40, 55, 55])
        #expect(SegmentLayout.squeezed([40, 90, 60], into: 90) == [30, 30, 30])
        #expect(SegmentLayout.squeezed([], into: 90) == [])
    }

    /// 12 at either side of the words, less where they need it, 4 at least.
    @Test func theRoomRoundTheWords() {
        let room = SegmentRoom(side: 12)
        #expect(room.side(words: 40, in: 90) == 12)
        #expect(room.side(words: 70, in: 90) == 10)
        #expect(room.side(words: 88, in: 90) == 4)
    }

    /// At the largest text they stand in a column before a word is broken.
    @Test func aColumnWhenTight() {
        let equal = SegmentLayout(gap: 4, fills: true, stacksWhenTight: true)
        #expect(equal.widths(natural: [40, 90, 60], offered: 308) == [100, 100, 100])
        #expect(equal.widths(natural: [40, 90, 60], offered: 270) == nil)
        let own = SegmentLayout(gap: 4, fills: false, stacksWhenTight: true)
        #expect(own.widths(natural: [40, 90, 60], offered: 198) == [40, 90, 60])
        #expect(own.widths(natural: [40, 90, 60], offered: 190) == nil)
    }
}

@Suite struct SwatchLayoutTests {
    /// Seven of them across a phone, edge to edge.
    @Test func spread() {
        let grid = SwatchLayout(gap: 8, spreads: true).grid(count: 7, side: 44, offered: 353)
        #expect(grid == .init(columns: 7, rows: 1, pitch: 51.5, width: 353))
    }

    /// Packed to the start where there is more room than they need.
    @Test func packed() {
        let grid = SwatchLayout(gap: 8, spreads: false).grid(count: 7, side: 44, offered: 700)
        #expect(grid == .init(columns: 7, rows: 1, pitch: 52, width: 356))
    }

    /// The rest go to a second row, in the columns of the first.
    @Test func wrapped() {
        let spread = SwatchLayout(gap: 8, spreads: true).grid(count: 7, side: 44, offered: 188)
        #expect(spread == .init(columns: 4, rows: 2, pitch: 48, width: 188))
        let packed = SwatchLayout(gap: 8, spreads: false).grid(count: 7, side: 44, offered: 200)
        #expect(packed == .init(columns: 4, rows: 2, pitch: 52, width: 200))
        #expect(SwatchLayout(gap: 8, spreads: true).grid(count: 7, side: 44, offered: 30).columns == 1)
        #expect(SwatchLayout(gap: 8, spreads: true).grid(count: 0, side: 44, offered: 353).rows == 0)
    }
}

@MainActor @Suite struct SegmentedTests {
    private func segmented(_ words: [String], stretch: Bool) -> some View {
        Segmented(
            kind: .filter, items: words.map { SegmentItem(value: $0, title: $0) }, selection: words[0],
            onChange: { _ in }, label: "Show", stretch: stretch)
    }

    /// A 44 segment in a 4 track, across the row or as wide as its words.
    @Test func size() throws {
        let across = try Measured(segmented(["List", "Board"], stretch: true), in: CGSize(width: 353, height: 200))
        #expect(across.size == CGSize(width: 353, height: 52))
        let words = try Measured(segmented(["List", "Board"], stretch: false), in: CGSize(width: 353, height: 200))
        #expect(words.size.height == 52)
        #expect(words.size.width < 200)
    }

    /// Four in a phone's row or a sheet's: a word gets the room round it
    /// before it is broken.
    @Test(arguments: [370, 354, 343]) func aWordIsNotBroken(width: Double) throws {
        let kinds = segmented(["Line", "Bars", "Calendar", "Figure"], stretch: true)
        #expect(try Measured(kinds, in: CGSize(width: width, height: 200)).size == CGSize(width: width, height: 52))
    }

    /// The owner's line of ink under the chosen words, which colour alone
    /// doesn't carry (I-30).
    @Test func theChosenOneHasALineOfInk() throws {
        let painted = try Painted.inWindow(
            segmented(["List", "Board"], stretch: true).environment(\.colorScheme, .light),
            size: CGSize(width: 353, height: 52))
        let ink = channels(UIColor(Palette.ink), .light)
        let column = Array(stride(from: 26.0, to: 48, by: 0.25))
        // Between the letters' feet and the plate's edge, under the middle of
        // the word: ink on the chosen one only.
        func lowestInk(at x: Double) -> Double? { column.last { isNear(painted.colour(x, $0), ink, within: 3) } }
        let chosen = try #require(lowestInk(at: 90))
        #expect(chosen > 35)
        #expect((lowestInk(at: 265) ?? 0) < chosen)
    }
}

@MainActor @Suite struct ChoiceTests {
    /// A press adds or takes one, and the picks stay in the options' order.
    @Test func chipsAreToggled() {
        let options = ["Running", "Water", "Mood"].map { ChipOption(value: $0, title: $0) }
        func toggled(_ value: String, _ isOn: Bool, _ picked: [String]) -> [String] {
            ChipToggleGroup.toggled(value, isOn: isOn, in: picked, options: options)
        }
        #expect(toggled("Water", true, ["Mood", "Running"]) == ["Running", "Water", "Mood"])
        #expect(toggled("Water", true, ["Water"]) == ["Water"])
        #expect(toggled("Running", false, ["Running", "Mood"]) == ["Mood"])
        #expect(toggled("Water", false, ["Mood"]) == ["Mood"])
    }

    @Test func chipSizes() throws {
        #expect(try Measured(ChipToggle(title: "Mood", isOn: .constant(false))).size.height == 44)
        #expect(try Measured(ChipToggle(title: "Mood", isOn: .constant(true))).size.height == 44)
        // With a second line it is two lines high, and so is one beside it (D-60).
        #expect(try Measured(ChipToggle(title: "Water", sub: "8 a day", isOn: .constant(false))).size.height == 48)
        #expect(try Measured(ChipToggle(title: "Journal", tall: true, isOn: .constant(true))).size.height == 48)
        let day = ChipRadioGroup(
            legend: "Day", hideLegend: true, options: [ChipOption(value: 0, title: "Today")], selection: .constant(0))
        #expect(try Measured(day).size.height == 44)
    }

    /// 40 tall where it is drawn, 44 to a finger; among fields, 52.
    @Test func selectSizes() throws {
        func height(_ look: SelectLook) throws -> CGFloat {
            try Measured(SelectMenu(
                label: "Who can see it", look: look, options: [SelectItem(value: 0, title: "Public")],
                selection: .constant(0))).size.height
        }
        #expect(try height(.sunken) == 44)
        #expect(try height(.outline) == 44)
        #expect(try height(.bare) == 44)
        #expect(try height(.field) == 52)
    }
}

@Suite struct StepperModelTests {
    private let goal = StepperModel(step: 0.5, decimals: nil, range: 0.5...50)

    /// The places are the step's own unless they are said.
    @Test func figures() {
        let en = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE")
        #expect(goal.text(5.5, locale: en) == "5.5" && goal.text(5.5, locale: de) == "5,5")
        #expect(goal.stepText(locale: en) == "0.5" && goal.stepText(locale: de) == "0,5")
        #expect(goal.places == 1)
        #expect(StepperModel(step: 1, decimals: nil, range: nil).places == 0)
        #expect(StepperModel(step: 5, decimals: 2, range: nil).places == 2)
        #expect(StepperModel(step: 1, decimals: nil, range: nil, format: { "\(Int($0)) h" }).text(3, locale: en) == "3 h")
    }

    /// Never under 0 unless a range says so; an infinite end is no end.
    @Test func limits() {
        let open = StepperModel(step: 1, decimals: nil, range: nil)
        #expect(open.lower == 0)
        #expect(open.upper == nil)
        #expect(open.isAtLeast(0))
        #expect(!open.isAtMost(1_000_000))
        #expect(open.value(for: .downArrow, from: 0) == 0)
        let any = StepperModel(step: 1, decimals: nil, range: -Double.infinity...Double.infinity)
        #expect(any.lower == nil)
        #expect(any.value(for: .downArrow, from: 0) == -1)
        #expect(goal.isAtLeast(0.5))
        #expect(goal.isAtMost(50))
        #expect(!goal.isAtMost(49.5))
    }

    @Test func keys() {
        #expect(goal.value(for: .upArrow, from: 5.5) == 6)
        #expect(goal.value(for: .downArrow, from: 5.5) == 5)
        #expect(goal.value(for: .pageUp, from: 5.5) == 10.5)
        #expect(goal.value(for: .pageDown, from: 5.5) == 0.5)
        #expect(goal.value(for: .home, from: 5.5) == 0.5)
        #expect(goal.value(for: .end, from: 5.5) == 50)
        #expect(goal.value(for: .leftArrow, from: 5.5) == nil, "the caret's")
        #expect(StepperModel(step: 1, decimals: nil, range: nil).value(for: .end, from: 5) == nil)
    }

    /// What was typed is kept as typed, within the limits; words that aren't a
    /// number are let go.
    @Test func typed() {
        let en = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE")
        #expect(goal.committed(nil, over: 5, locale: en) == nil)
        #expect(goal.committed("", over: 5, locale: en) == nil)
        #expect(goal.committed("99", over: 5, locale: en) == 50)
        #expect(goal.committed("0", over: 5, locale: en) == 0.5)
        #expect(goal.committed("7,5", over: 5, locale: en) == 7.5)
        let fine = StepperModel(step: 5, decimals: 2, range: 0...500)
        #expect(fine.committed("12.25", over: 5, locale: en) == 12.25, "not moved to a step of 5")
        let steps = StepperModel(step: 500, decimals: 2, range: nil)
        #expect(steps.committed("1,500", over: 5, locale: en) == 1500 && steps.committed("1,500", over: 5, locale: de) == 1.5)
        #expect(steps.committed("1.500", over: 5, locale: de) == 1500)
    }

    /// A grouped figure is typed over as a plain one, which reads back in every
    /// language.
    @Test func typedOver() {
        let de = Locale(identifier: "de_DE")
        let grouped = StepperModel(step: 500, decimals: 0, range: nil, format: { JSFormat.formatNum($0, locale: de) })
        #expect(grouped.text(12_500, locale: de) == "12.500" && grouped.plain(12_500) == "12500")
        #expect(StepperModel(step: 0.5, decimals: nil, range: nil, format: { "\($0)" }).plain(1.125) == "1.125", "as many places as it prints")
        #expect(goal.plain(5) == "5.0", "with no format, as it reads")
        let free = StepperModel(step: 0.5, decimals: nil, range: nil, format: { "\($0)" })
        #expect(free.places(typingOver: 1.125) == 3 && free.places(typingOver: 2) == 1, "read at the places it was filled with")
        #expect(free.committed("1.126", over: 1.125, locale: de) == 1, "not 1126")
    }
}

@MainActor @Suite struct StarRatingTests {
    @Test func sizes() throws {
        #expect(try Measured(StarRating(value: 7)).size == CGSize(width: 220, height: 44))
        #expect(try Measured(StarRating(value: 7, size: .sm, readOnly: true)).size.height == 16)
    }

    /// The path is the web's, corner to corner.
    @Test func theShape() {
        let box = StarShape().path(in: CGRect(x: 0, y: 0, width: 48, height: 48)).boundingRect
        #expect(abs(box.minX - 5.06) < 0.01 && abs(box.maxX - 42.94) < 0.01)
        #expect(abs(box.minY - 5.2) < 0.01 && abs(box.maxY - 40.92) < 0.01)
    }

    /// Three and a half: whole stars in the tracker's mark, half of the fourth,
    /// an outline of the last.
    @Test func halves() throws {
        let painted = try Painted(StarRating(value: 7, color: .plum).environment(\.colorScheme, .light))
        let mark = channels(UIColor(TrackerLabel.plum.palette.mark), .light)
        // Either side of each star's middle, level with its widest part.
        func isFilled(_ star: Int, _ dx: Double) -> Bool {
            isNear(painted.colour(Double(star) * 44 + 22 + dx, 22), mark, within: 3)
        }
        #expect(isFilled(0, -5) && isFilled(0, 5))
        #expect(isFilled(2, -5) && isFilled(2, 5))
        #expect(isFilled(3, -5) && !isFilled(3, 5))
        #expect(!isFilled(4, -5) && !isFilled(4, 5))
    }

    @Test func keys() {
        #expect(StarKey(KeyEquivalent.rightArrow) == .increment)
        #expect(StarKey(KeyEquivalent.upArrow) == .increment)
        #expect(StarKey(KeyEquivalent.leftArrow) == .decrement)
        #expect(StarKey(KeyEquivalent.downArrow) == .decrement)
        #expect(StarKey(KeyEquivalent.pageUp) == .pageUp)
        #expect(StarKey(KeyEquivalent.end) == .end)
        #expect(StarKey(KeyEquivalent("4")) == .digit(4))
        #expect(StarKey(KeyEquivalent("0")) == .clear)
        #expect(StarKey(KeyEquivalent.delete) == .clear)
        #expect(StarKey(KeyEquivalent.deleteForward) == .clear)
        #expect(StarKey(KeyEquivalent("\u{7F}")) == .clear)
        #expect(StarKey(KeyEquivalent("6")) == nil)
        #expect(StarKey(KeyEquivalent("n")) == nil)
    }
}
