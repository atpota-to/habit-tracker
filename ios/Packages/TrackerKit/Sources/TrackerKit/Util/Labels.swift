// Tracker colours (docs/ios/port/04-utils-core.md §2.13, §3.3; C-23 and C-283
// and the renames of 00-conventions §5; 10-design-system.md §3.1): the six
// labels and any colour (web D-36). A port of `src/utils/labels.js` (`LABELS`,
// `LABEL_IDS`, `labelOf`, `isCustomLabel`, `labelName`), `src/ui/labels.js`
// (the seven ids and their names, Swatches order) and
// `src/utils/trackerGlyph.js#colorIdOf`.
//
// A tracker's `color` field holds one of six label ids, or a hex colour of
// the owner's own. Absent, empty or unknown is grey, which is no colour. The
// views never turn either into paint themselves: `LabelTokens`
// (DesignTokens/) holds each label's roles, and works a hex's out through
// `CustomColor`.
//
// `labelOf` and `colorIdOf` take the raw field or, as the JS does too, the
// tracker record (`value.color`, any JSON value: `String(raw)` first).

import Foundation

/// The colour a tracker paints with, as the web's `data-label` holds it: one
/// of the six stored ids, grey (no colour), or a hex of the owner's own
/// (`#RRGGBB`, upper case; D-36). The seven named ones are the static
/// members and `allCases`, in the order the Swatches picker shows them
/// (`src/ui/labels.js`); `rawValue` is the id or the hex.
public struct TrackerLabel: RawRepresentable, Hashable, Codable, Sendable, CaseIterable {
    public let rawValue: String

    public static let brick = TrackerLabel(named: "brick")
    public static let slate = TrackerLabel(named: "slate")
    public static let mustard = TrackerLabel(named: "mustard")
    public static let moss = TrackerLabel(named: "moss")
    public static let plum = TrackerLabel(named: "plum")
    public static let kraft = TrackerLabel(named: "kraft")
    public static let grey = TrackerLabel(named: "grey")

    /// The seven named ones. A colour of the owner's own is never one.
    public static let allCases: [TrackerLabel] = [.brick, .slate, .mustard, .moss, .plum, .kraft, .grey]

    private init(named id: String) { rawValue = id }

    /// A named id exactly ("brick" … "grey"), or a hex beginning with `#`
    /// (three or six digits, either case), which is kept as `#RRGGBB` in
    /// upper case. Nil for anything else.
    public init?(rawValue: String) {
        if let named = Self.allCases.first(where: { JSText.utf8Equal($0.rawValue, rawValue) }) {
            self = named
        } else if rawValue.utf16.first == 0x23, let hex = CustomColor.normalizeHex(rawValue) {
            self.rawValue = hex
        } else {
            return nil
        }
    }

    /// A colour of the owner's own; nil for anything `normalizeHex` refuses.
    public static func custom(_ hex: String?) -> TrackerLabel? {
        CustomColor.normalizeHex(hex).map { TrackerLabel(named: $0) }
    }

    /// `isCustomLabel(id)`: a hex of the owner's own, not one of the seven.
    public var isCustom: Bool { rawValue.utf16.first == 0x23 }

    /// The hex of a colour of the owner's own; nil for a named one.
    public var hex: String? { isCustom ? rawValue : nil }

    /// Its name in the Swatches picker and for VoiceOver: "Brick" … "Grey"
    /// (`src/ui/labels.js#LABEL_NAMES`), and a hex as it is.
    /// `TrackerLabels.labelName` says "None" for grey instead, as
    /// `utils/labels.js` does.
    public var displayName: String {
        if isCustom { return rawValue }
        guard let first = rawValue.first else { return rawValue }
        return first.uppercased() + rawValue.dropFirst()
    }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let label = TrackerLabel(rawValue: raw) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Not a tracker colour: \(raw)"))
        }
        self = label
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// `src/utils/labels.js`: the six stored labels and how a raw `color` reads.
public enum TrackerLabels {
    /// One of `LABELS`: the id, its name and the hue (degrees) of the colour
    /// it once stood for (the web keeps it; nothing reads it since D-36,
    /// when a hex stopped being matched to its nearest label).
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

    /// `labelOf(raw)`: the colour a `color` value reads as, or nil for none
    /// (grey; never `.grey`). The value is trimmed (JS `trim`); lower-cased,
    /// a label id is itself; else one beginning with `#` that is a hex
    /// (three or six digits) is that colour, upper case. Anything else,
    /// "grey" and a hex without its `#` among them, is no colour.
    public static func labelOf(_ raw: String?) -> TrackerLabel? {
        guard let raw else { return nil }
        let value = JSText.trim(raw)
        if value.isEmpty { return nil }
        let id = GoalText.jsLowerCase(value)
        // JS `===`: code units, not Swift's canonical equivalence.
        if let label = ids.first(where: { JSText.utf8Equal($0.rawValue, id) }) { return label }
        guard value.utf16.first == 0x23 else { return nil }   // "#"
        return TrackerLabel.custom(value)
    }

    /// `labelName(id)`: a label's name ("Brick"), a hex as it is, else
    /// "None" (nil and grey, which is not one of `LABELS`).
    public static func labelName(_ id: TrackerLabel?) -> String {
        guard let id else { return "None" }
        if id.isCustom { return id.rawValue }
        return labels.first { $0.id == id }?.name ?? "None"
    }

    /// `trackerGlyph.js#colorIdOf` on a raw `color`: `labelOf(raw) ?? .grey`,
    /// the colour a view paints with.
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
}
