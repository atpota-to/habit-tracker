// utils/labels.js: the palette a tracker's colour comes from (spec §3.3, 00 C-23).

/// A tracker's label: one of the six a tracker can wear, or grey for none.
///
/// The cases are in the order the Swatches picker shows them. A view never
/// turns a label into a colour itself: it reads `LabelTokens` through the
/// design system's palette (10 §3.1).
///
/// `Codable` as its raw id, declared here because a `String` raw enum has
/// none unless it says so (00 §6.4 pitfall 32): the intent and widget
/// snapshots store a typed label (00 §3.16, §3.17).
public enum TrackerLabel: String, CaseIterable, Sendable, Codable {
    case brick, slate, mustard, moss, plum, kraft, grey

    /// "Brick" … "Grey": what Swatches and VoiceOver say. `TrackerLabels.labelName`
    /// is the JS's `labelName`, which says "None" where this says "Grey".
    public var displayName: String {
        guard let first = rawValue.first else { return rawValue }
        return first.uppercased() + rawValue.dropFirst()
    }
}

// Owed once K1.1 (Util/Core) and K1.2 (Model) are in the same tree. This file
// was built without them.
// - 04 §3.3's `labelOf(_ tracker: TrackerRef?) -> TrackerLabel?` and
//   `colorIdOf(_ tracker: TrackerRef?) -> TrackerLabel`, each reading
//   `tracker?.value.color` and calling the `String?` form below. 05 and 12
//   call `colorIdOf` with a tracker, and 00 §5 sends 10's and 11's own
//   spellings here. The JS reads `String(raw)`, so a record whose `color` is
//   not a string still answers there (the number 123456 is the hex #123456,
//   slate); the lexicon says string and this app writes nothing else. Whoever
//   adds the overloads says which it is: no label for a `color` that is not a
//   string (a deviation to record in 00 §7), or the JS's `String(raw)`.
// - `jsTrim` below becomes `JSText.trim` (00 §6.4 pitfall 8), and
//   `RGBA.mathRound` in DesignTokens/RGBA.swift becomes `jsRound` (pitfall 9).
// - 04 §5.12's `{}` vector is then a tracker with no `color`, not a nil raw
//   value (LabelsTests.labelOfFirstRow).

/// utils/labels.js: `LABELS`, `labelOf`, `labelName`.
public enum TrackerLabels {
    /// `LABELS`: the six labels with their names and the hue angle of the
    /// colour each once stood for, in picker order. Grey is not one of them.
    public static let labels: [(id: TrackerLabel, name: String, hue: Double)] = [
        (.brick, "Brick", 10),
        (.slate, "Slate", 212),
        (.mustard, "Mustard", 46),
        (.moss, "Moss", 78),
        (.plum, "Plum", 313),
        (.kraft, "Kraft", 35),
    ]

    /// `labelOf`: the label a raw `color` field names, or nil for no label.
    /// Never `.grey`: "grey", "gray", "none", an empty or unknown value and a
    /// hex with no real hue all answer nil, as the JS answers null.
    ///
    /// An id matches whatever its case, after a JS `trim()`. Anything else is
    /// read as a legacy hex (3 or 6 digits, `#` optional) and takes the label
    /// whose hue is nearest on the circle; the first in `labels` wins a tie.
    public static func labelOf(_ raw: String?) -> TrackerLabel? {
        guard let raw else { return nil }
        let v = jsTrim(raw)
        if v.isEmpty { return nil }
        // toLowerCase(). Only whether the value comes out as an id matters,
        // and there lowercased() agrees: both are locale-free (the Kelvin
        // sign is a "k" in both, a dotted capital I is not an "i" in either).
        // Compared by scalar: Swift's == would call two canonically equal
        // strings the same, and JS compares code units.
        let id = v.lowercased().unicodeScalars
        for label in labels where id.elementsEqual(label.id.rawValue.unicodeScalars) {
            return label.id
        }
        if id.elementsEqual("grey".unicodeScalars) || id.elementsEqual("gray".unicodeScalars)
            || id.elementsEqual("none".unicodeScalars) {
            return nil
        }
        guard let hsl = hexToHsl(v) else { return nil }
        if hsl.s < 0.12 || hsl.l < 0.08 || hsl.l > 0.94 { return nil }
        var best: TrackerLabel?
        var bestD = Double.infinity
        for label in labels {
            let apart = abs(hsl.h - label.hue)
            let d = min(apart, 360 - apart)
            if d < bestD {
                bestD = d
                best = label.id
            }
        }
        return best
    }

    /// utils/trackerGlyph.js#colorIdOf for a raw `color` field: the label, or
    /// grey for none. This is the total form a view asks for.
    public static func colorIdOf(_ raw: String?) -> TrackerLabel {
        labelOf(raw) ?? .grey
    }

    /// `labelName`: "Brick" … "Kraft", and "None" for grey or no label.
    public static func labelName(_ id: TrackerLabel?) -> String {
        labels.first { $0.id == id }?.name ?? "None"
    }

    // MARK: Inside

    /// `hexToHsl`: hue in degrees (0 ..< 360), saturation and lightness 0...1,
    /// or nil when the text is not three or six hex digits.
    static func hexToHsl(_ hex: String) -> (h: Double, s: Double, l: Double)? {
        // .trim().replace(/^#/, ''): one leading # goes.
        var units = Array(jsTrim(hex).utf16)
        if units.first == 0x23 { units.removeFirst() }
        // split('').map(c => c + c): by UTF-16 unit, as the JS counts length.
        if units.count == 3 { units = units.flatMap { [$0, $0] } }
        guard units.count == 6 else { return nil }
        var digits: [Double] = []
        for unit in units {
            switch unit {
            case 0x30...0x39: digits.append(Double(unit - 0x30))
            case 0x41...0x46: digits.append(Double(unit - 0x41 + 10))
            case 0x61...0x66: digits.append(Double(unit - 0x61 + 10))
            default: return nil
            }
        }
        let r = (digits[0] * 16 + digits[1]) / 255
        let g = (digits[2] * 16 + digits[3]) / 255
        let b = (digits[4] * 16 + digits[5]) / 255
        let hi = max(r, g, b)
        let lo = min(r, g, b)
        let d = hi - lo
        let l = (hi + lo) / 2
        if d == 0 { return (0, 0, l) }
        var h: Double
        if hi == r {
            // JS % keeps the dividend's sign, as truncatingRemainder does.
            h = ((g - b) / d).truncatingRemainder(dividingBy: 6)
        } else if hi == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        h *= 60
        if h < 0 { h += 360 }
        // `1 - Math.abs(2 * l - 1) || 1`: the || guards l = 0 and l = 1.
        let spread = 1 - abs(2 * l - 1)
        return (h, d / (spread == 0 ? 1 : spread), l)
    }

    /// `String.prototype.trim`: ECMAScript's WhiteSpace and LineTerminator
    /// sets, which are not `Character.isWhitespace` (U+FEFF is in, U+0085 is
    /// out). The same set as `JSText.trim` (00 §3.10), which takes its place
    /// when K1.1 is in the same tree (the note above `TrackerLabels`).
    static func jsTrim(_ s: String) -> String {
        let scalars = s.unicodeScalars
        var start = scalars.startIndex
        var end = scalars.endIndex
        while start < end, isJSSpace(scalars[start]) { start = scalars.index(after: start) }
        while end > start, isJSSpace(scalars[scalars.index(before: end)]) { end = scalars.index(before: end) }
        return String(scalars[start..<end])
    }

    private static func isJSSpace(_ u: Unicode.Scalar) -> Bool {
        switch u.value {
        case 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A,
             0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            true
        default:
            false
        }
    }
}
