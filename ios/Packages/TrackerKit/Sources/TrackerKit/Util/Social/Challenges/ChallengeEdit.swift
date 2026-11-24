import Foundation

// utils/challengeEdit.js (06 §2.24, §3.6; D13's More menu, data-map §2.14,
// §6.11): the owner's edit of a challenge, and leaving one.
//
// What the owner may change, and why not when they can't:
// - the name and what it's about: always;
// - when it starts: while it hasn't started and nobody else has joined;
// - when it ends: any time before it ends, never into the past once it
//   runs; once someone else has joined (or while who joined cannot be read)
//   it can only move later;
// - the target ("Reach 100 km"): while nobody else has joined.
// What it counts and how it is won stay fixed after create, as the store's
// `updateChallenge` keeps them.
//
// The window is read by local days against the date part as written
// (`Groups.phaseOf`, 06 fact 5), never as instants.
//
// Where this is narrower than the JS, on purpose: only a participation whose
// `tracker` and `challenge` are strings counts as one of yours. A stored
// target is the number the JS works out (`Double`), held in the goal as an
// `.int` where an `Int` holds it, else as the `.double` the JS holds (04's
// `GoalForm` rule).

/// The words for each lock (spec §7: a setting that cannot change says why).
public enum EditLock: String, Sendable, CaseIterable {
    case started = "Fixed once it starts."
    case ended = "Fixed: it has ended."
    case joined = "Fixed once someone else has joined."
    case unknown = "Fixed until who has joined can be read."
    case laterOnly = "Someone else has joined, so it can only move later."
    /// The end's lock while who joined is unknown: it says why without
    /// claiming anyone joined.
    case laterUnknown = "It can only move later until who has joined can be read."
}

/// What a target is typed in: an amount (km), hours, or a count of entries
/// or rows.
public enum TargetKind: String, Sendable, CaseIterable {
    case amount, hours, count
}

/// The target as the field shows it (targetField): a real number in `unit`,
/// stepped by `step`, and whether it may change now.
public struct TargetField: Sendable, Hashable {
    public var kind: TargetKind
    public var value: Double
    public var unit: String
    public var step: Double
    public var editable: Bool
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

/// Whether a date may change now, why not (`reason`, an `EditLock`'s words,
/// or `""`), and the earliest day it may take (`min`, nil when locked).
public struct EditFieldState: Sendable, Hashable {
    public var editable: Bool
    public var reason: String
    public var min: String?

    public init(editable: Bool, reason: String, min: String? = nil) {
        self.editable = editable
        self.reason = reason
        self.min = min
    }
}

/// What the owner may change now (editModel). `target` is nil when the goal
/// has none to edit (a race to the most, a streak).
public struct EditModel: Sendable, Hashable {
    public var phase: Groups.Phase
    public var start: EditFieldState
    public var end: EditFieldState
    public var target: TargetField?

    public init(phase: Groups.Phase, start: EditFieldState, end: EditFieldState, target: TargetField?) {
        self.phase = phase
        self.start = start
        self.end = end
        self.target = target
    }
}

/// The edit sheet's draft: dates as `YYYY-MM-DD`, the target as the field's
/// text (a real number; nil or `""` leaves it).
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

/// A field an edit sets, or takes off the record (JS `key: undefined`, which
/// the store's `{ ...value, ...fields }` writes as no key).
public enum FieldChange<T: Sendable & Hashable>: Sendable, Hashable {
    case set(T)
    case remove
}

/// The fields an edit saves (editFields): only what changed and is allowed
/// to. A nil change is a field left as it is.
public struct ChallengeEditFields: Sendable, Hashable {
    public var name: String
    /// `.remove` when the about text was cleared.
    public var description: FieldChange<String>?
    /// `.remove` for a day of the right shape that names no day
    /// (`2026-02-30`), which `dayIso` cannot write: the JS sets the key to
    /// `undefined`, which takes the date off the record.
    public var startDate: FieldChange<String>?
    public var endDate: FieldChange<String>?
    /// The challenge's goal with its new `targetValue`, every other key kept.
    public var goal: Goal?

    public init(name: String, description: FieldChange<String>? = nil, startDate: FieldChange<String>? = nil,
                endDate: FieldChange<String>? = nil, goal: Goal? = nil) {
        self.name = name
        self.description = description
        self.startDate = startDate
        self.endDate = endDate
        self.goal = goal
    }
}

/// The control an edit's problem belongs to.
public enum EditField: String, Sendable, CaseIterable {
    case name, start, end, target
}

/// The first problem with an edit, and its control.
public struct EditProblem: Sendable, Hashable {
    public var field: EditField
    public var message: String

    public init(field: EditField, message: String) {
        self.field = field
        self.message = message
    }
}

/// Leaving (leaveModel): whether the tracker you count it with is the copy
/// joining made for it (the only case where deleting it is offered), how
/// many entries it holds, the checkbox's words, and the other challenges of
/// yours that count with the copy (`also`) and the line that says so.
public struct LeaveModel: Sendable, Hashable {
    public var copy: Bool
    public var entries: Int
    public var label: String
    public var also: Int
    public var note: String

    public init(copy: Bool, entries: Int, label: String, also: Int, note: String) {
        self.copy = copy
        self.entries = entries
        self.label = label
        self.also = also
        self.note = note
    }
}

public enum ChallengeEdit {
    /// NAME_MAX and ABOUT_MAX, in Unicode scalars after a trim.
    public static let nameMax = 100
    public static let aboutMax = 1500

    /// othersJoined: how many people other than the owner are in it: `count`
    /// is everyone in it (nil when unknown), `ownerIn` whether the owner is
    /// one of them.
    public static func othersJoined(_ count: Double?, ownerIn: Bool = false) -> Int? {
        guard let count, count.isFinite else { return nil }
        return jsInt(saturating: max(0, count.rounded(.towardZero) - (ownerIn ? 1 : 0)))
    }

    /// targetField: the target as the field shows it: hours for time (to two
    /// places, a step of half an hour), a whole count of entries or rows, or
    /// the amount at the template's scale (a step of 0.1 or 0.01); nil when
    /// the goal has no target.
    public static func targetField(_ v: ChallengeValue) -> TargetField? {
        guard Groups.hasTarget(v), let g = Groups.goal(v) else { return nil }
        let raw = jsNumber(g["targetValue"])
        if Groups.names(v.raw["substrate"], "time") {
            return TargetField(kind: .hours, value: jsRound(raw / 3600 * 100) / 100, unit: "hours", step: 0.5)
        }
        if Groups.countsEntries(v) {
            return TargetField(kind: .count, value: raw.rounded(.towardZero), unit: Groups.isDataset(v) ? "rows" : "entries", step: 1)
        }
        let scale = Groups.clamp6(Groups.tpl(v)["scale"])
        return TargetField(kind: .amount, value: fromStored(raw, scale: scale), unit: Groups.unitOf(v),
                           step: scale == 0 ? 1 : 1 / Scale.pow10[min(scale, 2)])
    }

    /// targetToStored: a real target as the record stores it: seconds, a
    /// whole count, or scaled at the template's scale. Nil for a target that
    /// is not above 0. Always a whole number, which an `Int` holds for any
    /// target a person types (a target past 9.2e18 is a JS number too).
    public static func targetToStored(_ v: ChallengeValue, _ real: Double?) -> Double? {
        guard let t = real, t.isFinite, t > 0 else { return nil }
        if Groups.names(v.raw["substrate"], "time") { return jsRound(t * 3600) }
        if Groups.countsEntries(v) { return t.rounded(.towardZero) }
        return jsRound(t * Scale.pow10[Groups.clamp6(Groups.tpl(v)["scale"])])
    }

    /// editModel: what the owner may change now. `others` is the people
    /// other than the owner in it (`othersJoined`), nil when unknown: the
    /// fields that depend on it stay fixed and say why. The start never goes
    /// into the past; the end never before the start, nor before today once
    /// it runs.
    public static func editModel(_ c: ChallengeRef, now: Date, others: Int? = nil, cal: JSCalendar) -> EditModel {
        let v = ChallengeValue(raw: c.value)
        let phase = Groups.phaseOf(v, now: now, cal: cal)
        let today = cal.dayKey(now)
        let start = Groups.dayOf(value: v.raw["startDate"])
        let end = Groups.dayOf(value: v.raw["endDate"])
        let nobody = others == 0
        let joinReason = others == nil ? EditLock.unknown : .joined

        let startField: EditFieldState
        switch phase {
        case .ended: startField = EditFieldState(editable: false, reason: EditLock.ended.rawValue)
        case .active: startField = EditFieldState(editable: false, reason: EditLock.started.rawValue)
        case .upcoming:
            startField = nobody ? EditFieldState(editable: true, reason: "", min: today) : EditFieldState(editable: false, reason: joinReason.rawValue)
        }

        let endField: EditFieldState
        if phase == .ended {
            endField = EditFieldState(editable: false, reason: EditLock.ended.rawValue)
        } else {
            // Never into the past, never before it starts: the latest of the
            // two by code unit (`[…].sort().pop()`).
            let floor = [start, phase == .active ? today : ""].filter { !$0.isEmpty }.max { jsTextAfter($1, $0) } ?? today
            if nobody {
                endField = EditFieldState(editable: true, reason: "", min: floor)
            } else {
                endField = EditFieldState(editable: true, reason: (others == nil ? EditLock.laterUnknown : .laterOnly).rawValue,
                                          min: !end.isEmpty && jsTextAfter(end, floor) ? end : floor)
            }
        }

        var target = targetField(v)
        if phase == .ended {
            target?.editable = false
            target?.reason = EditLock.ended.rawValue
        } else if !nobody {
            target?.editable = false
            target?.reason = joinReason.rawValue
        } else {
            target?.editable = true
            target?.reason = ""
        }
        return EditModel(phase: phase, start: startField, end: endField, target: target)
    }

    /// editFields: the fields to save from a draft, or the first problem
    /// (then no fields). Only what changed, and is allowed to, is saved; a
    /// locked field's draft is never read.
    public static func editFields(_ c: ChallengeRef, draft: ChallengeEditDraft, model: EditModel)
        -> (fields: ChallengeEditFields?, problem: EditProblem?) {
        let v = c.value
        func fail(_ field: EditField, _ message: String) -> (fields: ChallengeEditFields?, problem: EditProblem?) {
            (nil, EditProblem(field: field, message: message))
        }
        let name = clip(draft.name, nameMax)
        if name.isEmpty { return fail(.name, "Give it a name.") }
        var fields = ChallengeEditFields(name: name)
        let about = clip(draft.about, aboutMax)
        if !JSText.utf8Equal(about, JSText.trim(jsTruthyText(v["description"]) ?? "")) {
            fields.description = about.isEmpty ? .remove : .set(about)
        }

        let curStart = Groups.dayOf(value: v["startDate"])
        let curEnd = Groups.dayOf(value: v["endDate"])
        let start = model.start.editable ? Groups.nonEmpty(draft.start ?? "") ?? curStart : curStart
        let end = Groups.nonEmpty(draft.end ?? "") ?? curEnd
        if model.start.editable && !JSText.utf8Equal(start, curStart) {
            if !LocalDay.isValid(start) { return fail(.start, "Pick a start.") }
            if let min = model.start.min, !min.isEmpty, jsTextAfter(min, start) { return fail(.start, "It can’t start in the past.") }
            fields.startDate = Groups.dayIso(start).map(FieldChange.set) ?? .remove
        }
        if model.end.editable && !JSText.utf8Equal(end, curEnd) {
            if !LocalDay.isValid(end) { return fail(.end, "Pick an end.") }
            if !start.isEmpty && jsTextAfter(start, end) { return fail(.end, "The end is before the start.") }
            if let min = model.end.min, !min.isEmpty, jsTextAfter(min, end) {
                let later = model.end.reason == EditLock.laterOnly.rawValue || model.end.reason == EditLock.laterUnknown.rawValue
                return fail(.end, later ? model.end.reason : "It can’t end in the past.")
            }
            fields.endDate = Groups.dayIso(end).map(FieldChange.set) ?? .remove
        } else if !start.isEmpty && !curEnd.isEmpty && jsTextAfter(start, end) {
            return fail(.start, "The start is after the end.")
        }

        if model.target?.editable == true, let target = draft.target, !target.isEmpty {
            // `Number(draft.target)`: JS trims it (" 12 " is 12), and text
            // that is no number is NaN.
            guard let stored = targetToStored(ChallengeValue(raw: v), jsNumber(.string(target))) else {
                return fail(.target, "Give it a target above 0.")
            }
            let goal = v["goal"]?.objectValue ?? [:]
            if stored != jsNumber(goal["targetValue"]) {
                var next = goal
                next["targetValue"] = Int(exactly: stored).map(JSONValue.int) ?? .double(stored)
                fields.goal = Goal(raw: next)
            }
        }
        return (fields, nil)
    }

    /// leaveModel: leaving a challenge. `copy` is true when the tracker you
    /// count it with is the copy joining made for it (joined by clone, its
    /// `source` the challenge); `label` is the checkbox's words with the
    /// honest count ("Also delete my copy (12 entries)"). A copy is public
    /// and set up like its challenge, so another challenge that counts the
    /// same thing picks it by default (D-3): `participations` are your own,
    /// and `nameOf(uri)` names another challenge where the caller can (nil
    /// or `""` when it cannot).
    public static func leaveModel(challenge: ChallengeRef?, participation: ParticipantRef?, tracker: TrackerRef?, entries: Int,
                                  participations: [ParticipantRef] = [], nameOf: ((String) -> String?)? = nil,
                                  locale: Locale) -> LeaveModel {
        let source = tracker?.value["source"]?.objectValue?["uri"]
        var copy = false
        if tracker != nil, Groups.names(participation?.value["joinedVia"], "clone"), let uri = challenge?.uri, !uri.isEmpty {
            copy = jsStrictEquals(source, .string(uri))
        }
        let n = max(0, entries)
        let count = n == 0 ? "nothing logged yet" : n == 1 ? "1 entry" : "\(JSFormat.formatNum(Double(n), locale: locale)) entries"
        var others: [String] = []
        if copy, let tracker, let uri = challenge?.uri {
            for p in participations {
                guard let mine = p.value["tracker"]?.stringValue, JSText.utf8Equal(mine, tracker.uri),
                      let other = p.value["challenge"]?.stringValue, !other.isEmpty, !JSText.utf8Equal(other, uri),
                      !others.contains(where: { JSText.utf8Equal($0, other) })
                else { continue }
                others.append(other)
            }
        }
        let name = others.count == 1 ? JSText.trim(nameOf?(others[0]) ?? "") : ""
        let note = others.isEmpty
            ? ""
            : others.count > 1 ? "It also counts for \(others.count) other challenges." : "It also counts for \(name.isEmpty ? "another challenge" : name)."
        return LeaveModel(copy: copy, entries: n, label: copy ? "Also delete my copy (\(count))" : "", also: others.count, note: note)
    }

    // MARK: - Underneath

    /// clip: `Array.from(String(s || '').trim()).slice(0, n).join('')`.
    private static func clip(_ s: String?, _ n: Int) -> String {
        JSText.scalarPrefix(JSText.trim(s ?? ""), n)
    }
}
