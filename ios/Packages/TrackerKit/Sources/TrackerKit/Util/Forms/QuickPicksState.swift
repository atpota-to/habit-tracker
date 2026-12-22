// Quick picks (docs/ios/port/12-screens-trackers.md §10.5;
// `src/screens/tracker/settings/PicksEditor.jsx`): the amounts a check-in card
// and the log sheet offer with one tap ("5 km", "10 km"), as chips with a
// remove button and an Add that opens a field. At most 12.
//
// A measured amount types and reads them in its owner's unit, at that unit's
// places; the draft keeps them at full precision, so a change of unit
// re-expresses them exactly. Two are the same when they read the same.

import Foundation

public struct QuickPicksState: Sendable, Hashable {
    /// `MAX_PICKS`.
    public static let most = 12
    public static let title = "Quick picks"
    public static let fieldLabel = "New quick pick"
    public static let addLabel = "Add a quick pick"

    /// The field is open.
    public private(set) var adding = false
    public private(set) var text = ""
    public private(set) var error = ""

    public init() {}

    public struct QuickPick: Sendable, Hashable, Identifiable {
        public var id: String
        /// "5 km", "3.11 mi".
        public var words: String

        public init(id: String, words: String) {
            self.id = id
            self.words = words
        }

        public var removeLabel: String { "Remove \(words)" }
    }

    /// The chips, a blank one left out.
    public static func picks(_ d: TrackerDraft, system: UnitSystem, locale: Locale) -> [QuickPick] {
        let reading = Reading(d, system: system, locale: locale)
        return rows(d).map { QuickPick(id: $0.id, words: reading.say(figure($0.value) ?? 0)) }
    }

    /// The unit beside the field.
    public static func unit(_ d: TrackerDraft, system: UnitSystem) -> String {
        TrackerForm.draftMeasure(d, system: system)?.unit ?? JSText.trim(d.config.unit ?? "")
    }

    /// Add is offered: not while its field is open, nor past the most.
    public func offersAdd(_ d: TrackerDraft) -> Bool { !adding && Self.rows(d).count < Self.most }

    public mutating func open() { adding = true }

    /// Done, or the last one that fits: the field closes and Add takes focus.
    public mutating func close() { self = Self() }

    public mutating func type(_ s: String) {
        text = s
        error = ""
    }

    /// The draft with the figure typed, in order of size; nil when the error
    /// says why. At the most, the field closes.
    public mutating func add(to d: TrackerDraft, makeId: () -> String, system: UnitSystem, locale: Locale) -> TrackerDraft? {
        guard !JSText.trim(text).isEmpty, let typed = Self.figure(text) else {
            error = "Use a number, like 5."
            return nil
        }
        let reading = Reading(d, system: system, locale: locale), rows = Self.rows(d), rounded = reading.round(typed)
        if rows.contains(where: { reading.asRead(Self.figure($0.value)) == rounded }) {
            error = "\(reading.measured == nil ? JSFormat.formatNum(rounded, locale: locale) : reading.say(rounded)) is already a quick pick."
            return nil
        }
        var pick = Drafts.emptyPreset(id: makeId())
        pick.value = jsNumberString(rounded)
        let next = (rows + [pick]).stableSorted { (Self.figure($0.value) ?? 0) < (Self.figure($1.value) ?? 0) }
        text = ""
        error = ""
        if next.count >= Self.most { close() }
        var out = d
        out.config.presets = next
        return out
    }

    /// The draft without one, and the chip whose Remove takes focus: the next,
    /// else the one before, else nil (Add).
    public static func remove(_ index: Int, from d: TrackerDraft) -> (draft: TrackerDraft, focus: Int?) {
        var next = rows(d)
        guard next.indices.contains(index) else { return (d, nil) }
        next.remove(at: index)
        var out = d
        out.config.presets = next
        return (out, WordsEditorState.focusAfterRemoving(index, left: next.count))
    }

    private static func rows(_ d: TrackerDraft) -> [PresetRow] {
        (d.config.presets ?? []).filter { !JSText.trim($0.value).isEmpty }
    }

    /// A comma reads as the decimal point; nil for anything not a number.
    private static func figure(_ s: String) -> Double? {
        var units = Array(s.unicodeScalars)
        if let comma = units.firstIndex(of: ",") { units[comma] = "." }
        let n = jsNumber(string: String(String.UnicodeScalarView(units)))
        return n.isFinite ? n : nil
    }

    /// How this draft's picks are read, typed and compared.
    private struct Reading {
        let measured: DraftMeasureState?
        let unit: String
        let places: Int
        let locale: Locale

        init(_ d: TrackerDraft, system: UnitSystem, locale: Locale) {
            measured = TrackerForm.draftMeasure(d, system: system)
            unit = QuickPicksState.unit(d, system: system)
            places = measured.map { Units.decimalsFor($0.unit) } ?? d.config.scale ?? 0
            self.locale = locale
        }

        func round(_ n: Double) -> Double {
            let power = Scale.pow10[Scale.clamp(places)]
            return jsRound(n * power) / power
        }

        /// A measured pick is compared at the places shown (3.106… mi is 5 km).
        func asRead(_ n: Double?) -> Double? { measured == nil ? n : n.map(round) }

        func say(_ n: Double) -> String {
            if let measured { return "\(Units.formatNumberIn(n, measured.unit, trim: true)) \(measured.unit)" }
            return "\(JSFormat.formatNum(n, locale: locale))\(unit.isEmpty ? "" : " \(unit)")"
        }
    }
}
