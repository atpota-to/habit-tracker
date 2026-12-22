// `StepValue` and `StarSteps` (docs/ios/port/10-design-system.md §9.4,
// §9.11, §13): every vector of §13, which Node printed from
// `AmountInput.jsx`, `CountInput.jsx`, `Stepper.jsx` and `StarRating.jsx`
// run as they are, and the walk `scripts/design/check-controls.mjs`
// makes over the stars (`choosingMore()`).

import Foundation
import Testing
@testable import TrackerKit

struct StepValueTests {
    // MARK: Steps

    @Test(arguments: [(0.1, 1), (0.25, 2), (1, 0), (1e-7, 7), (10, 0), (0.5, 1), (0.01, 2), (2.5e-7, 7), (1e21, 0)] as [(Double, Int)])
    func decimalsOfAStep(_ step: Double, _ places: Int) {
        #expect(StepValue.decimals(ofStep: step) == places)
    }

    /// On the step's grid, which starts at 0.
    @Test(arguments: [
        (7.35, 0.1, 7.4), (7.349999, 0.1, 7.3), (0.30000000000000004, 0.1, 0.3), (5.25, 0.5, 5.5),
        (2.5, 1, 3), (3.5, 1, 4), (-2, 1, 0), (1e-7, 1e-7, 1e-7),
        (5.23, 0.1, 5.2), (82.3, 0.5, 82.5), (333, 10, 330),
    ] as [(Double, Double, Double)])
    func roundsToTheStep(_ v: Double, _ step: Double, _ expected: Double) {
        #expect(StepValue.round(v, toStep: step) == expected)
    }

    /// Given places, a figure off the step's grid keeps what it says.
    @Test(arguments: [
        (5.23, 0.1, 2, 5.23), (82.3, 0.5, 1, 82.3), (333, 10, 0, 333), (5.876, 0.1, 2, 5.88),
        (7.35, 0.1, 2, 7.35), (0.005, 0.1, 2, 0.01), (1.005, 0.01, 2, 1.01), (2.675, 0.1, 2, 2.68),
        (0.30000000000000004, 0.1, 2, 0.3), (-1, 0.5, 1, 0),
    ] as [(Double, Double, Int, Double)])
    func roundsToThePlaces(_ v: Double, _ step: Double, _ places: Int, _ expected: Double) {
        #expect(StepValue.round(v, toStep: step, decimals: places) == expected)
    }

    @Test func limits() {
        #expect(StepValue.round(99.999, toStep: 1, decimals: 2, max: 99.5) == 99.5)
        #expect(StepValue.round(120, toStep: 1, max: 100) == 100)
        #expect(StepValue.round(3, toStep: 1, min: 5) == 5)
        // The grid starts at 0, not at the minimum.
        #expect(StepValue.round(6, toStep: 5, min: 1) == 5)
        // With no minimum a tie below 0 still rounds up, as Math.round does.
        #expect(StepValue.round(-2.5, toStep: 1, min: nil) == -2)
        #expect(StepValue.round(-2.6, toStep: 1, min: nil) == -3)
        #expect(StepValue.round(-0.3, toStep: 1, min: nil).sign == .plus)
        #expect(StepValue.round(-0.0, toStep: 1).sign == .plus)
    }

    /// Nudges and a drag of three steps move by the step from where the value is.
    @Test(arguments: [
        (5.23, 0.1, 2, 5.33, 5.13, 5.53), (82.3, 0.5, 1, 82.8, 81.8, 83.8), (333, 10, 0, 343, 323, 363),
    ] as [(Double, Double, Int, Double, Double, Double)])
    func nudges(_ v: Double, _ step: Double, _ places: Int, _ more: Double, _ less: Double, _ dragged: Double) {
        #expect(StepValue.round(v + step, toStep: step, decimals: places) == more)
        #expect(StepValue.round(v - step, toStep: step, decimals: places) == less)
        #expect(StepValue.round(v + 3 * step, toStep: step, decimals: places) == dragged)
    }

    /// The nudge's name and the value 5 beside it, in the default format.
    @Test(arguments: [
        (0.1, 2, "km", "0.1 km less", "0.1 km more", "5.00"),
        (0.1, nil, "km", "0.1 km less", "0.1 km more", "5.0"),
        (0.5, 1, "cm", "0.5 cm less", "0.5 cm more", "5.0"),
        (10, 0, "ml", "10 ml less", "10 ml more", "5"),
        (1, 2, "km", "1 km less", "1 km more", "5.00"),
        (0.25, 1, "kg", "0.25 kg less", "0.25 kg more", "5.0"),
        (0.5, 2, "mi", "0.5 mi less", "0.5 mi more", "5.00"),
        (0.1, 2, nil, "0.1 less", "0.1 more", "5.00"),
    ] as [(Double, Int?, String?, String, String, String)])
    func stepText(_ step: Double, _ places: Int?, _ unit: String?, _ less: String, _ more: String, _ five: String) {
        let format = { (v: Double) in StepValue.text(v, step: step, decimals: places) }
        let text = StepValue.stepText(step: step, decimals: places, format: format)
        #expect(A11yText.lessLabel(step: text, unit: unit) == less)
        #expect(A11yText.moreLabel(step: text, unit: unit) == more)
        #expect(format(5) == five)
    }

    /// A caller's format names the step only when the value keeps its places.
    @Test func stepTextUsesTheCallersFormat() {
        let format = { (v: Double) in "<\(jsNumberString(v))>" }
        #expect(StepValue.stepText(step: 0.5, format: format) == "<0.5>")
        #expect(StepValue.stepText(step: 0.5, decimals: 1, format: format) == "<0.5>")
        #expect(StepValue.stepText(step: 0.5, decimals: 2, format: format) == "0.5")
    }

    @Test(arguments: [
        ("5.", 5), (".5", 0.5), ("1,5", 1.5), ("1,5,3", nil), ("", nil), ("   ", nil), (" 7 ", 7), ("7", 7),
        ("abc", nil), ("Infinity", nil), ("1e3", 1000), ("-3", -3), ("1.5,3", nil), (",", nil), ("0", 0),
    ] as [(String, Double?)])
    func parseDecimal(_ text: String, _ expected: Double?) {
        #expect(StepValue.parseDecimal(text) == expected)
    }

    @Test func filterTyped() {
        #expect(StepValue.filterTyped("a1b2.5,c", decimals: 1) == "12.5,")
        #expect(StepValue.filterTyped("a1b2.5,c", decimals: 0) == "125")
        #expect(StepValue.filterTyped("-3 km", decimals: 2) == "3")
        #expect(StepValue.filterTyped("\u{0663}4", decimals: 0) == "4")   // an Arabic-Indic digit is not one
    }

    // MARK: Stars

    @Test(arguments: [
        (nil, 0), (0, 0), (7, 7), (7.5, 8), (6.5, 7), (-3, 0), (12, 10), (Double.nan, 0), (10.49, 10),
        (Double.infinity, 10),
    ] as [(Double?, Int)])
    func starClamp(_ value: Double?, _ expected: Int) {
        #expect(StarSteps.clamp(value) == expected)
    }

    @Test(arguments: [
        (0, "00000"), (1, "10000"), (2, "20000"), (3, "21000"), (4, "22000"), (5, "22100"), (6, "22200"),
        (7, "22210"), (8, "22220"), (9, "22221"), (10, "22222"),
    ])
    func starFills(_ shown: Int, _ expected: String) {
        let printed = StarSteps.fills(shown).map { fill in
            switch fill {
            case .empty: "0"
            case .half: "1"
            case .whole: "2"
            }
        }.joined()
        #expect(printed == expected)
    }

    @Test(arguments: [
        (0, 0, .unchanged), (5, 5, .unchanged), (5, 0, .set(nil)), (0, 12, .set(10)), (10, 12, .unchanged),
        (3, -2, .set(nil)),
    ] as [(Int, Int, StarChange)])
    func starChange(_ v: Int, _ n: Int, _ expected: StarChange) {
        #expect(StarSteps.change(from: v, to: n) == expected)
    }

    @Test(arguments: [
        // from 7
        (7, .increment, .set(8)), (7, .decrement, .set(6)), (7, .pageUp, .set(9)), (7, .pageDown, .set(5)),
        (7, .home, .set(1)), (7, .end, .set(10)), (7, .clear, .set(nil)),
        (7, .digit(1), .set(2)), (7, .digit(3), .set(6)), (7, .digit(5), .set(10)),
        // handled, and nothing changes
        (10, .increment, .unchanged), (10, .pageUp, .unchanged), (10, .end, .unchanged), (1, .home, .unchanged),
        (0, .decrement, .unchanged), (0, .clear, .unchanged), (8, .digit(4), .unchanged),
        // at the ends
        (9, .pageUp, .set(10)), (1, .decrement, .set(nil)), (1, .pageDown, .set(nil)), (2, .pageDown, .set(nil)),
        (0, .increment, .set(1)), (0, .pageUp, .set(2)),
    ] as [(Int, StarKey, StarChange)])
    func starKeys(_ v: Int, _ key: StarKey, _ expected: StarChange) {
        #expect(StarSteps.next(v, key: key) == expected)
    }

    /// From no value at all, → gives half a star.
    @Test func starKeysFromNothing() {
        #expect(StarSteps.next(StarSteps.clamp(nil), key: .increment) == .set(1))
    }

    /// A row 220 wide.
    @Test(arguments: [
        (-5, 1), (0, 1), (10, 1), (21.9, 1), (22, 2), (22.1, 2), (43.9, 2), (44, 3), (55, 3), (66, 4), (110, 6),
        (154, 8), (197.9, 9), (198, 10), (219.99, 10), (220, 10), (300, 10),
    ] as [(Double, Int)])
    func starPress(_ x: Double, _ expected: Int) {
        #expect(StarSteps.press(x: x, width: 220) == expected)
    }

    @Test func starPressBeforeLayout() {
        #expect(StarSteps.press(x: 0, width: 0) == nil)
        #expect(StarSteps.press(x: .nan, width: 220) == nil)
    }

    /// The value shown, pressed again, is cleared. A row 220 wide.
    @Test(arguments: [
        (nil, 0, .set(1)), (0, 55, .set(3)), (3, 55, .set(nil)), (3, 66, .set(4)), (10, 219, .set(nil)),
        (7, 160, .set(8)), (7, 140, .set(nil)),
    ] as [(Double?, Double, StarChange)])
    func starPressed(_ value: Double?, _ x: Double, _ expected: StarChange) throws {
        let picked = try #require(StarSteps.press(x: x, width: 220))
        #expect(StarSteps.afterPress(StarSteps.clamp(value), picked: picked) == expected)
    }

    /// The walk `check-controls.mjs#choosingMore()` makes, as one.
    @Test func theCheckControlsWalk() throws {
        var value: Int? = 7
        #expect(A11yText.starText(value) == "3½ stars")
        for (key, next, words) in [
            (StarKey.increment, 8, "4 stars"), (.pageDown, 6, "3 stars"), (.end, 10, "5 stars"),
            (.home, 1, "½ star"), (.digit(4), 8, "4 stars"), (.clear, nil, "No stars"),
        ] as [(StarKey, Int?, String)] {
            let change = StarSteps.next(StarSteps.clamp(value.map(Double.init)), key: key)
            #expect(change == .set(next), "\(key)")
            value = next
            #expect(A11yText.starText(value) == words, "\(key)")
        }
        let picked = try #require(StarSteps.press(x: 55, width: 220))   // a quarter of the way
        #expect(StarSteps.afterPress(0, picked: picked) == .set(3))
        #expect(A11yText.starText(3) == "1½ stars")
        #expect(A11yText.starText(9) == "4½ stars")   // the read-only one
    }
}
