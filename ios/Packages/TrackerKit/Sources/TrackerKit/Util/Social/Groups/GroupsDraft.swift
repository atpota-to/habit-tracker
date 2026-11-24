import Foundation

// utils/groups.js, starting one (06 §2.8 "Starting one", §3.7; plan P5.4,
// P6.10): the kinds a challenge can count from scratch, how it is won, the
// dates, what stops a draft, taking part as you make it, and the fields
// `createChallenge` writes.
//
// Where this is narrower than the JS, on purpose (no draft the screen builds
// does it):
// - a draft's `kind` that names a member of `Object.prototype`
//   (`constructor`) is no kind, where the JS reads that member;
// - a tracker's substrate is the one its collection names
//   (`RepoRecord.substrate`), so a record of no substrate gives no metric,
//   and its `inputMethod` and `rating` are read when they are a string and
//   an object (a value of another kind compares equal to nothing in the JS
//   either);
// - an `icon` that is not a string is not carried onto the fields;
// - a goal's figure is held as an `.int` where an `Int` holds it, else as
//   the `.double` the JS holds (`goalForWin`, 04's `GoalForm` rule).
//
// A `JSONObject` has no key order (01 §4.2), so the JS's key order of a goal
// and of `emptyDraft` is not a property here; a record's keys are ordered by
// the PDS when it writes them.

/// A kind a challenge can count from scratch (SCRATCH_KINDS).
public struct ScratchKind: Sendable, Hashable {
    public var id: String
    public var title: String
    public var sub: String
    public var icon: GlyphName
    public var substrate: Substrate
    public var inputMethod: InputMethod

    public init(id: String, title: String, sub: String, icon: GlyphName, substrate: Substrate, inputMethod: InputMethod) {
        self.id = id
        self.title = title
        self.sub = sub
        self.icon = icon
        self.substrate = substrate
        self.inputMethod = inputMethod
    }
}

/// What a new challenge is built from: one of your trackers, or a kind from
/// scratch.
public enum DraftSource: String, Sendable, Codable, CaseIterable {
    case tracker, scratch
}

/// Who a new challenge is for: anyone (a public challenge) or a group.
public enum DraftWhere: String, Sendable, Codable, CaseIterable {
    case `public`, group
}

/// Start something together's draft (emptyDraft). `scale` is the field's
/// text through `jsNumber`, NaN read as 0 (`clamp6` cuts and holds it);
/// `target` is the field's text (`Number(target) > 0` is tested).
public struct ChallengeDraft: Sendable, Hashable, Codable {
    public var source: DraftSource?
    public var trackerUri: String?
    public var kind: String?
    public var unit: String
    public var scale: Double
    public var win: String?
    public var target: String
    public var name: String
    public var start: String
    public var end: String
    public var `where`: DraftWhere
    public var group: String?
    public var groupName: String
    public var invitees: [Mention]
    public var takePart: Bool

    public init(source: DraftSource? = nil, trackerUri: String? = nil, kind: String? = nil, unit: String = "", scale: Double = 0,
                win: String? = nil, target: String = "", name: String = "", start: String, end: String, where: DraftWhere = .public,
                group: String? = nil, groupName: String = "", invitees: [Mention] = [], takePart: Bool = true) {
        self.source = source
        self.trackerUri = trackerUri
        self.kind = kind
        self.unit = unit
        self.scale = scale
        self.win = win
        self.target = target
        self.name = name
        self.start = start
        self.end = end
        self.where = `where`
        self.group = group
        self.groupName = groupName
        self.invitees = invitees
        self.takePart = takePart
    }
}

/// The metric a draft counts (metricOf). `scale` is 0...6.
public struct DraftMetric: Sendable, Hashable {
    public var substrate: Substrate
    public var inputMethod: String?
    public var unit: String
    public var scale: Int
    public var rating: RatingDef?

    public init(substrate: Substrate, inputMethod: String?, unit: String, scale: Int, rating: RatingDef?) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.unit = unit
        self.scale = scale
        self.rating = rating
    }
}

/// How a challenge can be won (winOptions): `daily`, `most`, `reach` or
/// `average`.
public struct WinOption: Sendable, Hashable {
    public var id: String
    public var title: String
    public var description: String

    public init(id: String, title: String, description: String) {
        self.id = id
        self.title = title
        self.description = description
    }
}

/// A step of Start something together.
public enum DraftStep: String, Sendable, CaseIterable {
    case what, rules, who
}

/// The control a draft's problem belongs to.
public enum DraftField: String, Sendable, CaseIterable {
    case source, tracker, kind, win, target, name, start, end, group
}

/// The first thing stopping a draft (draftProblem), with the step and the
/// control it belongs to, so the screen can mark and focus that control and
/// say the same words in the foot.
public struct DraftProblem: Sendable, Hashable {
    public var step: DraftStep
    public var field: DraftField
    public var message: String

    public init(step: DraftStep, field: DraftField, message: String) {
        self.step = step
        self.field = field
        self.message = message
    }
}

/// Taking part as you make it: the checkbox's label and the line under it.
public struct TakePart: Sendable, Hashable {
    public var label: String
    public var description: String

    public init(label: String, description: String) {
        self.label = label
        self.description = description
    }
}

/// The `createChallenge` fields of a draft (challengeFields). A nil
/// `startDate`, `endDate`, `goal`, `icon` or `allowlist` is a key the record
/// does not have.
public struct ChallengeFields: Sendable, Hashable {
    public var name: String
    public var substrate: Substrate
    public var startDate: String?
    public var endDate: String?
    public var goal: JSONObject?
    public var template: JSONObject
    public var icon: String?
    public var allowlist: [String]?

    public init(name: String, substrate: Substrate, startDate: String? = nil, endDate: String? = nil, goal: JSONObject? = nil,
                template: JSONObject = [:], icon: String? = nil, allowlist: [String]? = nil) {
        self.name = name
        self.substrate = substrate
        self.startDate = startDate
        self.endDate = endDate
        self.goal = goal
        self.template = template
        self.icon = icon
        self.allowlist = allowlist
    }

    /// The fields as a challenge's value, for `Groups.ruleLine` (draftRule)
    /// and the record `createChallenge` writes.
    public var asValue: ChallengeValue {
        var raw: JSONObject = ["name": .string(name), "substrate": .string(substrate.rawValue), "template": .object(template)]
        if let startDate { raw["startDate"] = .string(startDate) }
        if let endDate { raw["endDate"] = .string(endDate) }
        if let goal { raw["goal"] = .object(goal) }
        if let icon { raw["icon"] = .string(icon) }
        if let allowlist { raw["allowlist"] = .array(allowlist.map(JSONValue.string)) }
        return ChallengeValue(raw: raw)
    }
}

public extension Groups {
    /// SCRATCH_KINDS: what a challenge can count from scratch, the kinds a
    /// race or a streak makes sense for. Each `sub` fits one line of a
    /// two-up tile at 390pt (21 UTF-16 units at most).
    static let scratchKinds: [ScratchKind] = [
        ScratchKind(id: "amount", title: "An amount", sub: "Km run, pages read", icon: .amount, substrate: .number, inputMethod: .value),
        ScratchKind(id: "count", title: "A count", sub: "Glasses, push-ups", icon: .count, substrate: .number, inputMethod: .counter),
        ScratchKind(id: "yesno", title: "Yes or no", sub: "Meditated, no sugar", icon: .yesNo, substrate: .number, inputMethod: .toggle),
        ScratchKind(id: "time", title: "Time spent", sub: "Reading, practice", icon: .time, substrate: .time, inputMethod: .clock),
        ScratchKind(id: "notes", title: "Entries", sub: "Books finished, walks", icon: .notes, substrate: .list, inputMethod: .note),
    ]

    /// sourceTrackers: your trackers a challenge can be built from: not
    /// archived, of a challenge substrate (not a game), and not a number
    /// tracker that fills itself in from another collection (`connection`).
    static func sourceTrackers(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { t in
            guard !jsTruthy(t.value["archivedAt"]), let substrate = t.substrate, Challenge.substrates.contains(substrate) else { return false }
            return !(substrate == .number && jsTruthy(t.value["connection"]))
        }
    }

    /// metricOf: the metric a draft counts, from the tracker it is built from
    /// (found by `trackerUri`) or the kind picked from scratch (its unit for
    /// an amount or a count, its scale for an amount); nil until one is
    /// chosen.
    static func metricOf(_ d: ChallengeDraft?, trackers: [TrackerRef]) -> DraftMetric? {
        switch d?.source {
        case .tracker?:
            guard let uri = d?.trackerUri, let t = trackers.first(where: { JSText.utf8Equal($0.uri, uri) }), let substrate = t.substrate
            else { return nil }
            let v = t.value
            return DraftMetric(substrate: substrate, inputMethod: v["inputMethod"]?.stringValue.flatMap(nonEmpty),
                               unit: JSText.trim(jsTruthyText(v["unit"]) ?? ""), scale: clamp6(v["scale"]),
                               rating: v["rating"]?.objectValue.map(RatingDef.init(raw:)))
        case .scratch?:
            guard let d, let id = d.kind, let k = scratchKinds.first(where: { JSText.utf8Equal($0.id, id) }) else { return nil }
            let amount = k.inputMethod == .value || k.inputMethod == .counter
            return DraftMetric(substrate: k.substrate, inputMethod: k.inputMethod.rawValue, unit: amount ? JSText.trim(d.unit) : "",
                               scale: k.inputMethod == .value ? clamp6(d.scale) : 0, rating: nil)
        case nil:
            return nil
        }
    }

    /// winOptions: how it can be won, for a metric. A yes-or-no counts the
    /// days, a rating ranks its average, everything else races to the most
    /// or a target; a project ranks by steps done and has no choice (`[]`).
    static func winOptions(_ m: DraftMetric?) -> [WinOption] {
        guard let m, m.substrate != .project else { return [] }
        let daily = WinOption(id: "daily", title: "Every day", description: "The longest run of days wins.")
        if m.substrate == .number && m.inputMethod == "toggle" {
            return [daily, WinOption(id: "most", title: "Most days", description: "The most days done wins.")]
        }
        if m.substrate == .number && m.inputMethod == "rating" {
            return [WinOption(id: "average", title: "Highest average", description: "The best average wins."), daily]
        }
        let most: String
        switch m.substrate {
        case .time: most = "Most time"
        case .list: most = "Most entries"
        case .dataset: most = "Most rows"
        default: most = m.unit.isEmpty ? "Most in total" : "Most \(m.unit)"
        }
        return [
            WinOption(id: "most", title: most, description: "The biggest total wins."),
            WinOption(id: "reach", title: "Reach a target", description: "Everyone aims for the same figure; the board shows who is closest."),
            daily,
        ]
    }

    /// targetKind: what a target is typed in: hours for time, a count for
    /// entries or rows, else an amount.
    static func targetKind(_ m: DraftMetric?) -> TargetKind {
        switch m?.substrate {
        case .time?: .hours
        case .list?, .dataset?: .count
        default: .amount
        }
    }

    /// goalForWin: the challenge goal for a win (the shared `#goal` shape).
    /// A target is a real number in the field's words (hours for time): it
    /// is stored as seconds, a whole count, or scaled at the metric's scale;
    /// one that is not above 0 stores 0. Nil without a metric or a win.
    static func goalForWin(_ win: String?, _ m: DraftMetric?, target: String? = nil) -> JSONObject? {
        guard let m, let win, !win.isEmpty else { return nil }
        if win == "daily" { return ["type": "streak", "cadence": ["frequency": "daily"]] }
        let counts = m.substrate == .list || m.substrate == .dataset
        if win == "average" { return ["type": "reach", "basis": "value", "aggregation": "mean", "direction": "increase"] }
        var g: JSONObject = counts
            ? ["type": "reach", "basis": "count"]
            : m.substrate == .time
            ? ["type": "reach", "aggregation": "sum", "direction": "increase"]
            : ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase"]
        if win == "reach" {
            // `Number(target)`, the JS's default `null` reading 0.
            let t = jsNumber(target.map(JSONValue.string) ?? .null)
            guard t.isFinite, t > 0 else {
                g["targetValue"] = 0
                return g
            }
            let stored = m.substrate == .time ? jsRound(t * 3600) : counts ? t.rounded(.towardZero) : jsRound(t * Scale.pow10[Scale.clamp(m.scale)])
            g["targetValue"] = Int(exactly: stored).map(JSONValue.int) ?? .double(stored)
        }
        return g
    }

    /// scratchTemplate: the template a challenge from scratch stores (what a
    /// joiner's copy is built from): the input method, and for a number its
    /// unit and scale when it has them.
    static func scratchTemplate(_ m: DraftMetric?) -> JSONObject {
        guard let m else { return [:] }
        var out: JSONObject = ["inputMethod": m.inputMethod.map(JSONValue.string) ?? .null]
        if m.substrate == .number {
            if !m.unit.isEmpty { out["unit"] = .string(m.unit) }
            if m.scale != 0 { out["scale"] = .int(m.scale) }
        }
        return out
    }

    /// defaultDates: a new challenge's window: today to 29 days on (30
    /// days), local day keys.
    static func defaultDates(now: Date, cal: JSCalendar) -> (start: String, end: String) {
        let p = cal.parts(of: now)
        return (cal.dayKey(now), cal.dayKey(cal.make(p.year, p.month0, p.day + 29)))
    }

    /// emptyDraft: an empty draft for Start something together, over the
    /// default dates.
    static func emptyDraft(now: Date, cal: JSCalendar) -> ChallengeDraft {
        let dates = defaultDates(now: now, cal: cal)
        return ChallengeDraft(start: dates.start, end: dates.end)
    }

    /// draftProblem: the first thing stopping the draft at `step` (nil: all
    /// three steps in order), or nil. The rules step checks the win, the
    /// target, the name, then the dates: both a day, the end not before the
    /// start, the end not passed.
    static func draftProblem(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil,
                             cal: JSCalendar) -> DraftProblem? {
        // `draft || {}`: no draft has nothing set.
        let d = d ?? ChallengeDraft(start: "", end: "")
        let m = metricOf(d, trackers: trackers)
        let steps: [DraftStep] = step.map { [$0] } ?? [.what, .rules, .who]
        if steps.contains(.what) {
            switch d.source {
            case nil: return DraftProblem(step: .what, field: .source, message: "Pick what it counts.")
            case .tracker? where m == nil: return DraftProblem(step: .what, field: .tracker, message: "Pick one of your trackers.")
            case .scratch? where m == nil: return DraftProblem(step: .what, field: .kind, message: "Pick what it counts.")
            default: break
            }
        }
        if steps.contains(.rules) {
            let wins = winOptions(m)
            if !wins.isEmpty && !wins.contains(where: { w in d.win.map { JSText.utf8Equal($0, w.id) } ?? false }) {
                return DraftProblem(step: .rules, field: .win, message: "Pick how it’s won.")
            }
            if d.win == "reach" && !(jsNumber(.string(d.target)) > 0) {
                return DraftProblem(step: .rules, field: .target, message: "Set a target above 0.")
            }
            if JSText.trim(d.name).isEmpty { return DraftProblem(step: .rules, field: .name, message: "Give it a name.") }
            if !LocalDay.isValid(d.start) { return DraftProblem(step: .rules, field: .start, message: "Pick a start and an end.") }
            if !LocalDay.isValid(d.end) { return DraftProblem(step: .rules, field: .end, message: "Pick a start and an end.") }
            if jsTextAfter(d.start, d.end) { return DraftProblem(step: .rules, field: .end, message: "The end is before the start.") }
            if jsTextAfter(cal.dayKey(now), d.end) { return DraftProblem(step: .rules, field: .end, message: "The end has already passed.") }
        }
        if steps.contains(.who), d.where == .group, (d.group ?? "").isEmpty, JSText.trim(d.groupName).isEmpty {
            return DraftProblem(step: .who, field: .group, message: "Name the new group, or pick one.")
        }
        return nil
    }

    /// draftBlocker: why the draft cannot be made yet, in a sentence, or `""`.
    static func draftBlocker(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil, cal: JSCalendar) -> String {
        draftProblem(d, trackers: trackers, now: now, step: step, cal: cal)?.message ?? ""
    }

    /// bindsAsIs: can the tracker it is built from count for it as it is? It
    /// has to live where the challenge will (the leak rule), and a public
    /// challenge's board shows its totals, so it has to be public too (D-3).
    /// A new group has no tracker in it yet. `spaceOf` names a tracker's
    /// space.
    static func bindsAsIs(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool {
        guard let t else { return false }
        let at = spaceOf(t).flatMap(nonEmpty)
        if d?.where == .group {
            guard let group = d?.group, !group.isEmpty, let at else { return false }
            return JSText.utf8Equal(at, group)
        }
        return at == nil && names(t.value["visibility"], "public")
    }

    /// takePartWords: taking part as you make it: the checkbox's words, and
    /// why a new tracker counts for you where yours cannot as it is.
    static func takePartWords(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> TakePart {
        let name = nonEmpty(JSText.trim(jsTruthyText(t?.value["name"]) ?? "")) ?? "your tracker"
        if bindsAsIs(t, d, spaceOf: spaceOf) { return TakePart(label: "Take part, counting \(name)", description: "") }
        let label = "Take part with a tracker set up for it"
        guard let t else { return TakePart(label: label, description: "") }
        let inSpace = spaceOf(t).flatMap(nonEmpty) != nil
        let group = d?.where == .group
        if inSpace {
            return TakePart(label: label,
                            description: "\(name) is in a private space, so a new one set up the same way counts for you\(group ? " in the group" : "").")
        }
        if !group && !names(t.value["visibility"], "public") {
            return TakePart(label: label, description: "\(name) is off your profile, so a new public one set up the same way counts for you.")
        }
        if group {
            return TakePart(label: label, description: "\(name) isn’t in the group, so a new one set up the same way counts for you there.")
        }
        return TakePart(label: label, description: "")
    }

    /// setupLeaves: does starting it copy a private tracker's setup somewhere
    /// it isn't? A tracker in a space (its unit, choices, steps or fields and
    /// its icon become the template) built into a public challenge, or a
    /// group other than its own.
    static func setupLeaves(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool {
        guard let t, let at = spaceOf(t).flatMap(nonEmpty) else { return false }
        let ownGroup = d?.where == .group && (d?.group.map { JSText.utf8Equal($0, at) } ?? false)
        return !ownGroup
    }

    /// challengeFields: the `createChallenge` fields of a draft: the name
    /// (trimmed, at most 100 scalars), the substrate, the window (noon UTC on
    /// each day), the goal (none for a project), the template (the tracker's
    /// template keys, with its icon beside them, or the kind's), and the
    /// invitees as the allowlist (a public challenge only, with you first on
    /// it when `myDid` is not among them; a group is its members). Nil
    /// without a metric.
    static func challengeFields(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], myDid: String? = nil) -> ChallengeFields? {
        guard let d, let m = metricOf(d, trackers: trackers) else { return nil }
        var fields = ChallengeFields(name: JSText.scalarPrefix(JSText.trim(d.name), nameMax), substrate: m.substrate,
                                     startDate: dayIso(d.start), endDate: dayIso(d.end))
        if m.substrate != .project, let goal = goalForWin(d.win, m, target: d.target) { fields.goal = goal }
        if d.source == .tracker {
            let t = trackers.first { JSText.utf8Equal($0.uri, d.trackerUri ?? "") }
            fields.template = Challenge.templateFromTracker(t)
            if let icon = t?.value["icon"]?.stringValue, !icon.isEmpty { fields.icon = icon }
        } else {
            fields.template = scratchTemplate(m)
        }
        // An allowlist makes the board count only the people on it (the
        // AppView enforces it), so the one who made it is on it too.
        var dids: [String] = []
        for p in d.invitees where !p.did.isEmpty && !dids.contains(where: { JSText.utf8Equal($0, p.did) }) {
            dids.append(p.did)
        }
        if d.where != .group && !dids.isEmpty {
            if let myDid, !myDid.isEmpty, !dids.contains(where: { JSText.utf8Equal($0, myDid) }) {
                fields.allowlist = [myDid] + dids
            } else {
                fields.allowlist = dids
            }
        }
        return fields
    }

    /// draftRule: the rule a draft would print ("Most km in October"), for
    /// the summary as you set it up; `""` without a metric.
    static func draftRule(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], words: DateWords) -> String {
        guard let fields = challengeFields(d, trackers: trackers) else { return "" }
        return ruleLine(fields.asValue, words: words)
    }
}
