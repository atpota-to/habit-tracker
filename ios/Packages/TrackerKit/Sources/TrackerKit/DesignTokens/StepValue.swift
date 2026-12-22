// The number inputs' arithmetic (docs/ios/port/10-design-system.md §9.4,
// §9.11, §13): `StepValue` is what `src/ui/AmountInput.jsx`,
// `CountInput.jsx` and `Stepper.jsx` each hold a copy of (`decimalsOf`,
// `clamp`, the typed figure, the nudges' names), and `StarSteps` the half
// stars of `src/ui/StarRating.jsx`. Pure: the views call them.

import Foundation

public enum StepValue {
    /// The places a step is written with: the digits after the point as JS
    /// `String(step)` prints it, or an `e-` form's exponent (0.1 is 1, 0.25
    /// is 2, 1 is 0, 1e-7 is 7).
    public static func decimals(ofStep step: Double) -> Int {
        let text = jsNumberString(step)
        if let e = text.range(of: "e-") { return Int(text[e.upperBound...]) ?? 0 }
        guard let dot = text.firstIndex(of: ".") else { return 0 }
        return text.distance(from: text.index(after: dot), to: text.endIndex)
    }

    /// A value put on its grid, then within `min` and `max`. With `decimals`
    /// nil the grid is the step (from 0, not from `min`) and the result has
    /// the step's places; given, the grid is the places, so a figure typed
    /// between two steps keeps what it said (5.23 stepping by 0.1 at 2 places
    /// stays 5.23).
    public static func round(_ v: Double, toStep step: Double, decimals: Int? = nil,
                             min lower: Double? = 0, max upper: Double? = nil) -> Double {
        let places = decimals ?? Self.decimals(ofStep: step)
        let quantum = decimals.map { pow(10, -Double($0)) } ?? step
        // toFixed(6) first, so 7.35 / 0.1 (73.49999999999999) rounds as 73.5.
        let steps = jsRound(jsNumber(string: jsToFixed(v / quantum, 6)))
        var x = jsNumber(string: jsToFixed(steps * quantum, places))
        if let lower { x = Swift.max(lower, x) }
        if let upper { x = Swift.min(upper, x) }
        return x + 0   // a value rounded up to -0 is 0
    }

    /// The default printing of a value: at `decimals` places, else the
    /// step's own ("5.9", "5.00").
    public static func text(_ v: Double, step: Double, decimals: Int? = nil) -> String {
        jsToFixed(v, decimals ?? Self.decimals(ofStep: step))
    }

    /// The step as a nudge names it ("0.1 km less"): printed as the value is,
    /// or at its own places when the value keeps others.
    public static func stepText(step: Double, decimals: Int? = nil, format: (Double) -> String) -> String {
        let own = Self.decimals(ofStep: step)
        return (decimals ?? own) == own ? format(step) : jsToFixed(step, own)
    }

    /// What `CountInput` and `Stepper` let into their field: digits, and "."
    /// or "," when the value has decimals.
    public static func filterTyped(_ text: String, decimals: Int) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { s in
            ("0" ... "9").contains(s) || (decimals > 0 && (s == "." || s == ","))
        }))
    }

    /// A typed figure: trimmed, its first "," read as ".", then a JS number.
    /// nil for nothing typed or anything that isn't a finite number, when the
    /// field goes back to its value.
    public static func parseDecimal(_ text: String) -> Double? {
        var draft = text
        if let comma = draft.firstIndex(of: ",") { draft.replaceSubrange(comma ... comma, with: ".") }
        draft = JSText.trim(draft)
        guard !draft.isEmpty else { return nil }
        let n = jsNumber(string: draft)
        return n.isFinite ? n : nil
    }
}

// MARK: - Half stars

/// How much of one star is filled.
public enum StarFill: Sendable, Hashable, CaseIterable {
    case empty, half, whole
}

/// What a change to a rating asks for: nothing, or the new half stars (nil
/// clears them).
public enum StarChange: Sendable, Hashable {
    case unchanged
    case set(Int?)
}

/// The keys a star rating takes.
public enum StarKey: Sendable, Hashable {
    /// A half star up or down: the arrows.
    case increment, decrement
    /// A whole star up or down.
    case pageUp, pageDown
    /// Half a star, five stars.
    case home, end
    /// Delete, Forward Delete and "0".
    case clear
    /// "1" to "5": that many whole stars.
    case digit(Int)
}

/// `StarRating.jsx`: a rating is 0 (none) to 10 half stars.
public enum StarSteps {
    /// Five stars, in halves.
    public static let max = 10

    /// The rating shown for a value: rounded, 0 to 10; nil and NaN are none.
    public static func clamp(_ value: Double?) -> Int {
        guard let value, !value.isNaN else { return 0 }
        return Int(Swift.max(0, Swift.min(Double(max), jsRound(value))))
    }

    /// The five stars of a rating, first to last.
    public static func fills(_ shown: Int) -> [StarFill] {
        (0 ..< 5).map { i in
            let left = shown - 2 * i
            return left >= 2 ? .whole : left == 1 ? .half : .empty
        }
    }

    /// The web's `set(n)`: from the rating `v` (0 is none) to `n`, where
    /// anything under 1 clears it and anything over 10 is 10.
    public static func change(from v: Int, to n: Int) -> StarChange {
        let next: Int? = n >= 1 ? Swift.min(max, n) : nil
        let current: Int? = v == 0 ? nil : v
        return next == current ? .unchanged : .set(next)
    }

    /// The web's `onKeyDown`: the change a key asks for.
    public static func next(_ v: Int, key: StarKey) -> StarChange {
        let target = switch key {
        case .increment: v + 1
        case .decrement: v - 1
        case .pageUp: v + 2
        case .pageDown: v - 2
        case .home: 1
        case .end: max
        case .clear: 0
        case .digit(let d): d * 2
        }
        return change(from: v, to: Swift.max(0, Swift.min(max, target)))
    }

    /// The web's `at`: the half star under a press at `x` in a row `width`
    /// wide, 1 to 10; nil before the row has a width.
    public static func press(x: Double, width: Double) -> Int? {
        guard width > 0, width.isFinite, !x.isNaN else { return nil }
        let within = Swift.min(Swift.max(x, 0), width - 0.01)
        return Int((within / width * Double(max)).rounded(.down)) + 1
    }

    /// A press on the value already shown clears it.
    public static func afterPress(_ v: Int, picked n: Int) -> StarChange {
        change(from: v, to: n == v ? 0 : n)
    }
}
