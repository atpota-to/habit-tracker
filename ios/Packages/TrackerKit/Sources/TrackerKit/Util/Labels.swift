// Tracker labels (docs/ios/port/04-utils-core.md §2.13, §3.3; C-23 and the
// renames of 00-conventions §5; 10-design-system.md §3.1): the palette a
// tracker's colour comes from. A port of `src/utils/labels.js` (`LABELS`,
// `LABEL_IDS`, `labelOf`, `labelName`), `src/ui/labels.js` (the seven ids and
// their names, Swatches order) and `src/utils/trackerGlyph.js#colorIdOf`.
//
// A tracker's `color` field holds one of six label ids; absent, empty or
// unknown is grey, which is no label. Older values (a hex somebody wrote into
// `color`) map onto the nearest label by hue. The views never turn an id into
// a colour themselves: `LabelTokens` (DesignTokens/) holds each label's roles.
//
// `labelOf` and `colorIdOf` take the raw field or, as the JS does too, the
// tracker record (`value.color`, any JSON value: `String(raw)` first).

import Foundation

/// A tracker's label, as the views paint it: the six stored ids and grey (no
/// label), in the order the Swatches picker shows them (`src/ui/labels.js`).
public enum TrackerLabel: String, CaseIterable, Codable, Sendable {
    case brick, slate, mustard, moss, plum, kraft, grey

    /// Its name in the Swatches picker and for VoiceOver: "Brick" … "Grey"
    /// (`src/ui/labels.js#LABEL_NAMES`). `TrackerLabels.labelName` says "None"
    /// for grey instead, as `utils/labels.js` does.
    public var displayName: String {
        switch self {
        case .brick: "Brick"
        case .slate: "Slate"
        case .mustard: "Mustard"
        case .moss: "Moss"
        case .plum: "Plum"
        case .kraft: "Kraft"
        case .grey: "Grey"
        }
    }
}

/// `src/utils/labels.js`: the six stored labels and how a raw `color` reads.
public enum TrackerLabels {
    /// One of `LABELS`: the id, its name and the hue (degrees) of the colour
    /// it once stood for, which a legacy hex is matched against.
    public struct Entry: Sendable, Hashable {
        public let id: TrackerLabel
        public let name: String
        public let hue: Double

        public init(id: TrackerLabel, name: String, hue: Double) {
            self.id = id
            self.name = name
            self.hue = hue
        }
    }

    /// `LABELS`: the six, in picker order. Grey is not one of them.
    public static let labels: [Entry] = [
        Entry(id: .brick, name: "Brick", hue: 10),
        Entry(id: .slate, name: "Slate", hue: 212),
        Entry(id: .mustard, name: "Mustard", hue: 46),
        Entry(id: .moss, name: "Moss", hue: 78),
        Entry(id: .plum, name: "Plum", hue: 313),
        Entry(id: .kraft, name: "Kraft", hue: 35),
    ]

    /// `LABEL_IDS`: `[brick, slate, mustard, moss, plum, kraft]`, the values a
    /// record stores.
    public static let ids: [TrackerLabel] = labels.map(\.id)

    /// `labelOf(raw)`: the label a `color` value reads as, or nil for no label
    /// (grey; never `.grey`). The value is trimmed (JS `trim`) and lower-cased;
    /// a label id is itself; "grey", "gray" and "none" are no label; else a
    /// hex (`#` optional, 3 or 6 digits) maps to the label of the nearest hue,
    /// the first in `labels` order on a tie, unless its saturation is under
    /// 0.12 or its lightness under 0.08 or over 0.94 (no label). Anything else
    /// is no label.
    public static func labelOf(_ raw: String?) -> TrackerLabel? {
        guard let raw else { return nil }
        let value = JSText.trim(raw)
        if value.isEmpty { return nil }
        let id = value.lowercased()
        // JS `===`: code units, not Swift's canonical equivalence.
        if let label = ids.first(where: { JSText.utf8Equal($0.rawValue, id) }) { return label }
        if JSText.utf8Equal(id, "grey") || JSText.utf8Equal(id, "gray") || JSText.utf8Equal(id, "none") { return nil }
        guard let hsl = hsl(ofHex: value) else { return nil }
        if hsl.s < 0.12 || hsl.l < 0.08 || hsl.l > 0.94 { return nil }
        var best: TrackerLabel?
        var bestDistance = Double.infinity
        for label in labels {
            let raw = abs(hsl.h - label.hue)
            let distance = min(raw, 360 - raw)
            if distance < bestDistance {
                bestDistance = distance
                best = label.id
            }
        }
        return best
    }

    /// `labelName(id)`: the label's name ("Brick"), else "None" (nil and grey,
    /// which is not one of `LABELS`).
    public static func labelName(_ id: TrackerLabel?) -> String {
        guard let id, let entry = labels.first(where: { $0.id == id }) else { return "None" }
        return entry.name
    }

    /// `trackerGlyph.js#colorIdOf` on a raw `color`: `labelOf(raw) ?? .grey`,
    /// the label a view paints with.
    public static func colorIdOf(_ raw: String?) -> TrackerLabel {
        labelOf(raw) ?? .grey
    }

    /// `labelOf(tracker)`: the record's `value.color`; absent or `null` is no
    /// label, any other value is read through JS `String(raw)` (`jsString`).
    public static func labelOf(_ tracker: TrackerRef?) -> TrackerLabel? {
        guard let raw = tracker?.value["color"], raw != .null else { return nil }
        return labelOf(jsString(raw))
    }

    /// `colorIdOf(tracker)`: `labelOf(tracker) ?? .grey`.
    public static func colorIdOf(_ tracker: TrackerRef?) -> TrackerLabel {
        labelOf(tracker) ?? .grey
    }

    /// labels.js `hexToHsl`: `#` optional (one is stripped), 3 or 6 hex
    /// digits (JS `length` counts UTF-16 units, so anything else fails the
    /// digit test). The arithmetic is the JS's, step for step (JS `%` keeps
    /// the dividend's sign: `truncatingRemainder`).
    static func hsl(ofHex value: String) -> (h: Double, s: Double, l: Double)? {
        var units = Array(JSText.trim(value).utf16)
        if units.first == 0x23 { units.removeFirst() }   // "#"
        if units.count == 3 { units = units.flatMap { [$0, $0] } }
        guard units.count == 6 else { return nil }
        var digits: [Int] = []
        for unit in units {
            switch unit {
            case 0x30...0x39: digits.append(Int(unit) - 0x30)
            case 0x41...0x46: digits.append(Int(unit) - 0x41 + 10)
            case 0x61...0x66: digits.append(Int(unit) - 0x61 + 10)
            default: return nil
            }
        }
        let r = Double(digits[0] * 16 + digits[1]) / 255
        let g = Double(digits[2] * 16 + digits[3]) / 255
        let b = Double(digits[4] * 16 + digits[5]) / 255
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let d = maxC - minC
        let l = (maxC + minC) / 2
        if d == 0 { return (0, 0, l) }
        var h: Double
        if maxC == r {
            h = ((g - b) / d).truncatingRemainder(dividingBy: 6)
        } else if maxC == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        h *= 60
        if h < 0 { h += 360 }
        let denominator = 1 - abs(2 * l - 1)
        return (h, d / (denominator == 0 ? 1 : denominator), l)
    }
}
