// The owner's edit of a challenge, and leaving one (docs/ios/port/
// 06-utils-social.md §2.24, §3.6; vectors §5.14; `src/utils/challengeEdit.js`).
//
// WHAT THE OWNER MAY CHANGE, and why not when they can't: the name and what
// it's about always; the start while it hasn't started and nobody else has
// joined; the end any time before it ends, never into the past, and only later
// once someone else has joined, so nobody loses days they were counting on;
// the target while nobody else has joined. What it counts and how it's won
// stay fixed after create.
//
// "NOBODY ELSE" HAS TO BE KNOWN: a public challenge's people come from the
// AppView, a group's from its board. While neither can say, the fields that
// depend on it stay fixed and say why.
//
// LEAVING may take the copy joining made with it, never a tracker of your own
// that you bound to it.

import Foundation

/// Why a field can't change (spec §7: a lock says its reason).
public enum EditLock: String, Sendable {
    case started = "Fixed once it starts."
    case ended = "Fixed: it has ended."
    case joined = "Fixed once someone else has joined."
    case unknown = "Fixed until who has joined can be read."
    case laterOnly = "Someone else has joined, so it can only move later."
    case laterUnknown = "It can only move later until who has joined can be read."
}

/// The target as its field shows it: a real number (km, hours, entries), a
/// measured one in the viewer's unit at its places.
public struct TargetField: Sendable, Hashable {
    public var kind: TargetKind
    public var value: Double
    public var unit: String
    public var step: Double
    public var editable: Bool
    /// An `EditLock`'s words, or ''.
    public var reason: String

    public init(kind: TargetKind, value: Double, unit: String, step: Double, editable: Bool = false, reason: String = "") {
        self.kind = kind
        self.value = value
        self.unit = unit
        self.step = step
        self.editable = editable
        self.reason = reason
    }
}

/// Whether a date can change now, and from which day.
public struct EditFieldState: Sendable, Hashable {
    public var editable: Bool
    /// An `EditLock`'s words, or ''. An end that can only move later is
    /// editable with one.
    public var reason: String
    /// The first day it can be, a day key.
    public var min: String?

    public init(editable: Bool, reason: String = "", min: String? = nil) {
        self.editable = editable
        self.reason = reason
        self.min = min
    }
}

/// What the owner may change now.
public struct EditModel: Sendable, Hashable {
    public var phase: Groups.Phase
    public var start: EditFieldState
    public var end: EditFieldState
    /// nil when the goal has none to edit (a race to the most, a streak).
    public var target: TargetField?

    public init(phase: Groups.Phase, start: EditFieldState, end: EditFieldState, target: TargetField? = nil) {
        self.phase = phase
        self.start = start
        self.end = end
        self.target = target
    }
}

/// The edit's fields as typed; the dates as day keys.
public struct ChallengeEditDraft: Sendable, Hashable {
    public var name: String?
    public var about: String?
    public var start: String?
    public var end: String?
    public var target: String?

    public init(name: String? = nil, about: String? = nil, start: String? = nil, end: String? = nil, target: String? = nil) {
        self.name = name
        self.about = about
        self.start = start
        self.end = end
        self.target = target
    }
}

/// A change to a field that can also be taken off the record.
public enum FieldChange<Value: Sendable & Hashable>: Sendable, Hashable { case set(Value), remove }

/// What to save: only what changed, and is allowed to. nil is unchanged.
public struct ChallengeEditFields: Sendable, Hashable {
    public var name: String
    public var description: FieldChange<String>?
    public var startDate: String?
    public var endDate: String?
    /// The goal with its new target.
    public var goal: Goal?

    public init(name: String, description: FieldChange<String>? = nil, startDate: String? = nil, endDate: String? = nil,
                goal: Goal? = nil) {
        self.name = name
        self.description = description
        self.startDate = startDate
        self.endDate = endDate
        self.goal = goal
    }
}

/// The control an edit's problem belongs to.
public enum EditField: String, Sendable { case name, start, end, target }

/// The first thing stopping an edit.
public struct EditProblem: Sendable, Hashable {
    public var field: EditField
    public var message: String

    public init(field: EditField, message: String) {
        self.field = field
        self.message = message
    }
}

/// Leaving a challenge, in words.
public struct LeaveModel: Sendable, Hashable {
    /// The tracker is the copy joining made for it: the only case where
    /// deleting it is offered.
    public var copy: Bool
    public var entries: Int
    /// The checkbox's words with the honest count, or ''.
    public var label: String
    /// Your other challenges that count with the copy.
    public var also: Int
    /// The line that says so under the checkbox, or ''.
    public var note: String

    public init(copy: Bool, entries: Int, label: String = "", also: Int = 0, note: String = "") {
        self.copy = copy
        self.entries = entries
        self.label = label
        self.also = also
        self.note = note
    }
}

public enum ChallengeEdit {
    /// The most characters (code points) a description keeps.
    public static let aboutMax = 1500

    /// How many people other than the owner are in it, of everyone in it; nil
    /// when that isn't known.
    public static func othersJoined(_ count: Double?, ownerIn: Bool = false) -> Int? {
        guard let count, count.isFinite, let n = Int(exactly: count.rounded(.towardZero)) else { return nil }
        return max(0, n - (ownerIn ? 1 : 0))
    }

    /// A measured target's figures opts (D-24): a number template that
    /// measures, or a form's goal on a measured column or total; nil for free
    /// text.
    private static func measuredOpts(_ v: ChallengeValue?, _ template: FigureHolder) -> FigureOpts? {
        switch v?.raw["substrate"]?.stringValue {
        case "number": Figures.isMeasured(template) ? FigureOpts() : nil
        case "dataset": FigureHelpers.goalFigureOpts(template, goal: v?.raw["goal"]?.objectValue)
        default: nil
        }
    }

    private static func template(_ v: ChallengeValue?) -> JSONObject { v?.raw["template"]?.objectValue ?? [:] }

    /// Typed in hours: a time challenge's target, or a workout's goal on its
    /// moving time (D-28), both stored in whole seconds.
    private static func isTyped(inHours v: ChallengeValue?) -> Bool {
        let substrate = v?.raw["substrate"]?.stringValue
        if substrate == "time" { return true }
        guard substrate == "dataset", let goal = v?.raw["goal"]?.objectValue, Units.isString(goal["basis"], "field") else {
            return false
        }
        let template = template(v)
        let column = (template["fields"]?.arrayValue ?? []).lazy.compactMap(\.objectValue)
            .first { Units.jsSame($0["key"], goal["key"]) }
        return Workout.isMovingField(WorkoutSubject(jsObject: template), column)
    }

    private static func counts(_ v: ChallengeValue?) -> Bool {
        let substrate = v?.raw["substrate"]?.stringValue
        return substrate == "list" || substrate == "dataset" || Units.isString(v?.raw["goal"]?.objectValue?["basis"], "count")
    }

    /// The target as its field shows it, or nil when the goal has none to edit.
    ///
    /// A form's goal on a free-text column or a total reads as a count here, as
    /// the web's does, though the rule names the column (06 §6 item 12).
    public static func targetField(_ v: ChallengeValue, viewer: UnitsViewer) -> TargetField? {
        guard Groups.hasTarget(v) else { return nil }
        let goal = v.raw["goal"]?.objectValue, raw = jsNumber(goal?["targetValue"])
        if isTyped(inHours: v) { return TargetField(kind: .hours, value: jsRound(raw / 3600 * 100) / 100, unit: "hours", step: 0.5) }
        let template = template(v), holder = FigureHolder(jsObject: template)
        let isNumber = v.raw["substrate"]?.stringValue == "number"
        if let opts = measuredOpts(v, holder) {
            // A number goal is stored at the template's scale; a form's at its
            // column's (a total's at 0).
            let shown = isNumber ? Figures.storedToDisplayNumber(holder, raw, viewer: viewer)
                : Figures.recordToDisplay(holder, fromStored(raw, scale: FigureHelpers.goalStoredScale(holder, goal: goal)), opts,
                                          viewer: viewer)
            let places = Figures.figureDecimals(holder, opts, viewer: viewer)
            return TargetField(kind: .amount, value: jsNumber(string: jsToFixed(shown ?? 0, places)),
                               unit: Figures.figureUnit(holder, opts, viewer: viewer),
                               step: Figures.figureStep(holder, opts, viewer: viewer))
        }
        if counts(v) {
            let unit = v.raw["substrate"]?.stringValue == "dataset"
                ? Workout.sportOf(WorkoutSubject(jsObject: template))?.plural ?? "rows" : "entries"
            return TargetField(kind: .count, value: raw.rounded(.towardZero), unit: unit, step: 1)
        }
        let scale = Groups.clamp6(template["scale"])
        return TargetField(kind: .amount, value: fromStored(raw, scale: scale),
                           unit: jsTruthy(template["unit"]) ? JSText.trim(jsString(template["unit"])) : "",
                           step: scale == 0 ? 1 : 1 / Scale.pow10[min(scale, 2)])
    }

    /// `targetPlaces(v)`: the places its field is filled at (`targetField`),
    /// which a typed one is read by.
    private static func targetPlaces(_ v: ChallengeValue, viewer: UnitsViewer) -> Int {
        if isTyped(inHours: v) { return 2 }
        let template = template(v), holder = FigureHolder(jsObject: template)
        if let opts = measuredOpts(v, holder) { return Figures.figureDecimals(holder, opts, viewer: viewer) }
        return counts(v) ? 0 : Groups.clamp6(template["scale"])
    }

    /// A real target as the record stores it: seconds, a whole count, or
    /// scaled; a measured one typed in the viewer's unit, stored in the base.
    /// nil for none, one that isn't above 0, or one no record can hold.
    public static func targetToStored(_ v: ChallengeValue, _ real: Double?, viewer: UnitsViewer) -> Int? {
        guard let real, real.isFinite, real > 0 else { return nil }
        if isTyped(inHours: v) { return toStored(real * 3600) }
        let template = template(v), holder = FigureHolder(jsObject: template)
        if measuredOpts(v, holder) != nil {
            return v.raw["substrate"]?.stringValue == "dataset"
                ? FigureHelpers.goalTyped(holder, goal: v.raw["goal"]?.objectValue, display: real, viewer: viewer)
                : Figures.displayToStoredNumber(holder, real, viewer: viewer)
        }
        if counts(v) { return toStored(real.rounded(.towardZero)) }
        return toStored(real, scale: Groups.clamp6(template["scale"]))
    }

    /// What the owner may change now. `others` is `othersJoined`'s count, nil
    /// while it can't be read.
    public static func editModel(_ c: ChallengeRef, now: Date, others: Int? = nil, cal: JSCalendar,
                                 viewer: UnitsViewer) -> EditModel {
        let v = c.challenge
        let phase = Groups.phaseOf(v, now: now, cal: cal), today = cal.dayKey(now)
        let start = Groups.startDay(v), end = Groups.endDay(v)
        let nobody = others == 0, joinReason: EditLock = others == nil ? .unknown : .joined

        let startField: EditFieldState
        switch phase {
        case .ended: startField = EditFieldState(editable: false, reason: EditLock.ended.rawValue)
        case .active: startField = EditFieldState(editable: false, reason: EditLock.started.rawValue)
        case .upcoming:
            startField = nobody ? EditFieldState(editable: true, min: today)
                : EditFieldState(editable: false, reason: joinReason.rawValue)
        }

        var endField = EditFieldState(editable: false, reason: EditLock.ended.rawValue)
        if phase != .ended {
            // Never into the past, never before it starts.
            var floor = phase == .active || start.isEmpty ? today : start
            if !start.isEmpty, Analytics.precedes(floor, start) { floor = start }
            if nobody {
                endField = EditFieldState(editable: true, min: floor)
            } else {
                let reason: EditLock = others == nil ? .laterUnknown : .laterOnly
                endField = EditFieldState(editable: true, reason: reason.rawValue,
                                          min: !end.isEmpty && Analytics.precedes(floor, end) ? end : floor)
            }
        }

        var target = targetField(v, viewer: viewer)
        target?.editable = phase != .ended && nobody
        target?.reason = phase == .ended ? EditLock.ended.rawValue : nobody ? "" : joinReason.rawValue
        return EditModel(phase: phase, start: startField, end: endField, target: target)
    }

    /// The fields to save from a draft, or its first problem. Only what changed
    /// (and is allowed to) is in the fields.
    ///
    /// A measured target left as it was shown writes nothing: read back from
    /// the viewer's unit it would not be the stored figure (62.14 mi is not
    /// 100 km to the metre). `locale` is the viewer's, which the target is read
    /// by.
    public static func editFields(_ c: ChallengeRef, draft: ChallengeEditDraft, model: EditModel, viewer: UnitsViewer,
                                  locale: Locale) -> (fields: ChallengeEditFields?, problem: EditProblem?) {
        func fail(_ field: EditField, _ message: String) -> (ChallengeEditFields?, EditProblem?) {
            (nil, EditProblem(field: field, message: message))
        }
        let v = c.challenge
        let name = JSText.scalarPrefix(JSText.trim(draft.name ?? ""), Groups.nameMax)
        if name.isEmpty { return fail(.name, "Give it a name.") }
        var fields = ChallengeEditFields(name: name)
        let about = JSText.scalarPrefix(JSText.trim(draft.about ?? ""), aboutMax)
        let was = v.raw["description"]
        if about != (jsTruthy(was) ? JSText.trim(jsString(was)) : "") { fields.description = about.isEmpty ? .remove : .set(about) }

        func typed(_ day: String?, else current: String) -> String { day.flatMap { $0.isEmpty ? nil : $0 } ?? current }
        let curStart = Groups.startDay(v), curEnd = Groups.endDay(v)
        let start = model.start.editable ? typed(draft.start, else: curStart) : curStart
        let end = typed(draft.end, else: curEnd)
        if model.start.editable, start != curStart {
            if JSEpoch.isoDay(start) == nil { return fail(.start, "Pick a start.") }
            if let min = model.start.min, Analytics.precedes(start, min) { return fail(.start, "It can’t start in the past.") }
            fields.startDate = Groups.dayIso(start)
        }
        if model.end.editable, end != curEnd {
            if JSEpoch.isoDay(end) == nil { return fail(.end, "Pick an end.") }
            if !start.isEmpty, Analytics.precedes(end, start) { return fail(.end, "The end is before the start.") }
            if let min = model.end.min, Analytics.precedes(end, min) {
                let laterOnly = [EditLock.laterOnly, .laterUnknown].contains { $0.rawValue == model.end.reason }
                return fail(.end, laterOnly ? model.end.reason : "It can’t end in the past.")
            }
            fields.endDate = Groups.dayIso(end)
        } else if !start.isEmpty, !curEnd.isEmpty, Analytics.precedes(end, start) {
            return fail(.start, "The start is after the end.")
        }

        if let target = model.target, target.editable, let text = draft.target, !text.isEmpty {
            let real = typedNumber(text, locale: locale, places: targetPlaces(v, viewer: viewer))
            let isMeasured = measuredOpts(v, FigureHolder(jsObject: template(v))) != nil
            if !(isMeasured && real == target.value) {
                let stored = targetToStored(v, real, viewer: viewer)
                // A measured one's step is its unit's: its base unit holds the rest.
                let isWhole = target.kind == .count || (target.kind == .amount && target.step == 1 && !isMeasured)
                if isWhole, stored != nil, real != real.rounded(.towardZero) { return fail(.target, Groups.wholeTarget) }
                // Too small to be stored as anything but 0.
                guard let stored, stored > 0 else { return fail(.target, "Give it a target above 0.") }
                var goal = v.raw["goal"]?.objectValue ?? [:]
                if Double(stored) != jsNumber(goal["targetValue"]) {
                    goal["targetValue"] = .int(stored)
                    fields.goal = Goal(raw: goal)
                }
            }
        }
        return (fields, nil)
    }

    /// Leaving. A copy is public and set up like the challenge, so another
    /// challenge that counts the same thing picks it by default (D-3); deleting
    /// it takes it out of those too, and `note` says so. `nameOf` names another
    /// challenge by its URI where the caller can.
    public static func leaveModel(challenge: ChallengeRef?, participation: ParticipantRef?, tracker: TrackerRef?, entries: Int,
                                  participations: [ParticipantRef] = [], nameOf: ((String) -> String?)? = nil,
                                  locale: Locale) -> LeaveModel {
        let n = max(0, entries)
        guard let tracker, let uri = challenge?.uri, !uri.isEmpty, Units.isString(participation?.value["joinedVia"], "clone"),
              Units.isString(tracker.value["source"]?.objectValue?["uri"], uri) else { return LeaveModel(copy: false, entries: n) }
        let count = n == 0 ? "nothing logged yet" : n == 1 ? "1 entry" : "\(JSFormat.formatNum(Double(n), locale: locale)) entries"
        var others: [String] = []
        var seen: Set<String> = [uri, ""]
        for p in participations where Units.isString(p.value["tracker"], tracker.uri) {
            if let other = p.value["challenge"]?.stringValue, seen.insert(other).inserted { others.append(other) }
        }
        let note: String
        switch others.count {
        case 0: note = ""
        case 1:
            let name = JSText.trim(nameOf?(others[0]) ?? "")
            note = "It also counts for \(name.isEmpty ? "another challenge" : name)."
        default: note = "It also counts for \(others.count) other challenges."
        }
        return LeaveModel(copy: true, entries: n, label: "Also delete my copy (\(count))", also: others.count, note: note)
    }
}
