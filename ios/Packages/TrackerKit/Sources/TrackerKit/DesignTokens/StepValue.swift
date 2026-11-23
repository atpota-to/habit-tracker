// The arithmetic of the web's three number inputs (10 §13): AmountInput.jsx,
// CountInput.jsx and Stepper.jsx each carry their own copy of `decimalsOf`
// and `clamp`, word for word, and read a typed figure the same way.
//
// Every step is the JS's, on the JS's own number primitives (`jsToFixed`,
// `jsRound`, `Number(text)`), not on a platform formatter: the point of the
// rounding is which side of a tie a double lands on, and `String(format:)`
// answers that with the C library's rules.

/// A value held to a step: rounded to it without float drift, clamped to a
/// range, printed with the step's decimals, and read back from typed text.
public enum StepValue {
    // MARK: The step

    /// `decimalsOf(step)`: the digits after the point of the step as JS
    /// prints it (`0.1` is 1, `0.25` is 2, `1` is 0), or the exponent of an
    /// `e-` form (`1e-7` is 7).
    ///
    /// It reads the printed text and nothing else, as the JS does, so
    /// `1.5e-7` is 7 (its exponent) where the digits would say 8, and a step
    /// that is not a number has none.
    public static func decimals(ofStep step: Double) -> Int {
        let text = Array(jsNumberString(step).utf8)
        let e = UInt8(ascii: "e")
        let minus = UInt8(ascii: "-")
        if let at = text.indices.first(where: { $0 + 1 < text.count && text[$0] == e && text[$0 + 1] == minus }) {
            // Number(t.split('e-')[1]): the exponent's digits.
            var exponent = 0
            for digit in text[(at + 2)...] { exponent = exponent * 10 + Int(digit &- 48) }
            return exponent
        }
        // (t.split('.')[1] || '').length
        guard let point = text.firstIndex(of: UInt8(ascii: ".")) else { return 0 }
        return text.count - point - 1
    }

    // MARK: Rounding and clamping

    /// `clamp(v)`: `v` on the step's grid, then inside `min...max`.
    ///
    ///     x = Math.round(Number((v / step).toFixed(6))) * step
    ///     x = Number(x.toFixed(decimals))
    ///
    /// The first `toFixed` takes the drift out of the division (7.35 / 0.1
    /// is 73.49999999999999 and has to round as 73.5), the second out of the
    /// product (3 * 0.1 is 0.30000000000000004). A tie goes up, as
    /// `Math.round` sends it. The grid starts at 0, not at `min`.
    ///
    /// `min` is 0 unless the caller says otherwise, as on the web; pass nil
    /// for no lower bound. A NaN stays NaN through both bounds.
    ///
    /// JS throws for a step with more than 100 decimals (`toFixed(101)`);
    /// here such a step is read at 100.
    public static func round(_ v: Double, toStep step: Double, min: Double? = 0, max: Double? = nil) -> Double {
        var x = jsRound(jsStringToNumber(jsToFixed(v / step, 6))) * step
        x = jsStringToNumber(jsToFixed(x, decimals(ofStep: step)))
        if let min { x = jsMathMax(min, x) }
        if let max { x = jsMathMin(max, x) }
        return x
    }

    /// `set(v)`: the value a control hands to `onChange` for `v`, or nil
    /// when rounding and clamping leave `current` as it is (the web calls
    /// nothing then).
    public static func change(
        from current: Double, to v: Double, step: Double, min: Double? = 0, max: Double? = nil
    ) -> Double? {
        let x = round(v, toStep: step, min: min, max: max)
        return x != current ? x : nil
    }

    /// The value the inputs work from: `Number.isFinite(value) ? value : 0`.
    public static func current(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return value
    }

    /// Whether the minus nudge is at its limit: `min != null && current <= min`.
    public static func isAtMin(_ current: Double, min: Double? = 0) -> Bool {
        guard let min else { return false }
        return current <= min
    }

    /// Whether the plus nudge is at its limit: `max != null && current >= max`.
    public static func isAtMax(_ current: Double, max: Double?) -> Bool {
        guard let max else { return false }
        return current >= max
    }

    /// Where a sideways drag of `dx` points has taken AmountInput's number:
    /// `from + Math.round(dx / dragStep) * step`, one step for each
    /// `dragStep` points, from the value the drag started at. Hand it to
    /// `change(from:to:step:min:max:)`, which rounds and clamps it.
    public static func dragTarget(from start: Double, dx: Double, step: Double, dragStep: Double = 8) -> Double {
        start + jsRound(dx / dragStep) * step
    }

    // MARK: Printing

    /// How the figure reads by default in AmountInput and Stepper:
    /// `Number(v).toFixed(decimals)`, so a step of 0.1 shows "5.0" and a
    /// step of 1 shows "5".
    public static func text(_ v: Double, step: Double) -> String {
        jsToFixed(v, decimals(ofStep: step))
    }

    /// How CountInput prints its figure: the step's decimals for a decimal
    /// step, else the number as JS prints it (`String(value)`: "6", and
    /// "6.5" if a caller hands a whole step a half).
    public static func countText(_ v: Double, step: Double) -> String {
        let places = decimals(ofStep: step)
        return places != 0 ? jsToFixed(v, places) : jsNumberString(v)
    }

    // MARK: Reading what was typed

    /// The number a typed figure commits, or nil for "no value" (the field
    /// goes back to what it showed): Stepper's and CountInput's `commit`,
    /// and what a number Field's caller does.
    ///
    ///     const n = Number(draft.replace(',', '.').trim())
    ///     if (draft.trim() !== '' && Number.isFinite(n)) set(n)
    ///
    /// The **first** comma becomes a point, so "1,5" is 1.5 and "1,5,3" is
    /// no value. The rest is JS `Number()`: "5." is 5, ".5" is 0.5, "1e3" is
    /// 1000 and "0x10" is 16, while "Infinity", "1 5" and "12px" are no
    /// value. Whitespace at either end is dropped; nothing but whitespace is
    /// no value.
    public static func parseDecimal(_ text: String) -> Double? {
        guard !JSText.trim(text).isEmpty else { return nil }
        return typedNumber(text)
    }

    /// AmountInput's own reading of its field (`finishEdit`), which tests
    /// the draft untrimmed (`draft !== ''`): the same as `parseDecimal`,
    /// except that a draft of nothing but whitespace is 0 there, because
    /// `Number("  ")` is 0. Only the empty draft is no value.
    public static func parseAmountDraft(_ text: String) -> Double? {
        guard !text.isEmpty else { return nil }
        return typedNumber(text)
    }

    /// What Stepper and CountInput keep of each keystroke: digits, and for a
    /// decimal step "." and "," too (`/[^0-9.,]/g` or `/[^0-9]/g` removed).
    /// AmountInput keeps everything.
    public static func filterTyped(_ text: String, step: Double) -> String {
        let decimal = decimals(ofStep: step) != 0
        var kept = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar {
            case "0"..."9": kept.append(scalar)
            case ".", ",": if decimal { kept.append(scalar) }
            default: break
            }
        }
        return String(kept)
    }

    /// `Number(draft.replace(',', '.').trim())`, nil unless it is finite.
    private static func typedNumber(_ text: String) -> Double? {
        var scalars = text.unicodeScalars
        if let comma = scalars.firstIndex(of: ",") {
            scalars.replaceSubrange(comma...comma, with: CollectionOfOne("." as Unicode.Scalar))
        }
        let n = jsStringToNumber(String(scalars))
        return n.isFinite ? n : nil
    }
}

// MOVE(K1.1): belongs in Util/Core/JSNumber.swift, beside jsRound.

/// JS `Math.max(a, b)`: NaN when either is NaN, and +0 over -0. Swift's
/// `max` returns whichever argument a NaN is not compared out of, and either
/// zero.
func jsMathMax(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    if a == b { return a.sign == .minus ? b : a }
    return a > b ? a : b
}

/// JS `Math.min(a, b)`: NaN when either is NaN, and -0 under +0.
func jsMathMin(_ a: Double, _ b: Double) -> Double {
    if a.isNaN || b.isNaN { return .nan }
    if a == b { return a.sign == .minus ? a : b }
    return a < b ? a : b
}
