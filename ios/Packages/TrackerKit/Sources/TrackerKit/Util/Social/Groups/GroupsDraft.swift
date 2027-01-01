// Starting a challenge (docs/ios/port/06-utils-social.md §2.8 "Starting one",
// §3.7; vectors §5.13; `src/utils/groups.js`): what it can count, how it is
// won, the dates, what stops a draft and which control that belongs to, taking
// part as you make it, and the record's fields.
//
// WHAT A TARGET STORES (D-24). A measured amount is typed in the viewer's unit
// and stored in the dimension's base (100 mi is 160934400), so the functions
// that write or print one take a `viewer`. The ids a win can have, and so what
// stops a draft, are the same for everyone.
//
// THE PRIVACY GATES. `bindsAsIs`: a tracker counts for its maker's challenge
// only where the challenge lives (the leak rule), and a public challenge's
// board shows its totals, so it has to be public too. `setupLeaves`: building
// from a tracker in a space copies its setup out of that space, which the
// screen says. The template never carries a column's `visibility`, a pin or a
// tracker's metrics (`Challenge.templateFromTracker`).

import Foundation

/// A kind of thing a challenge can count from scratch.
public struct ScratchKind: Sendable, Hashable, Identifiable {
    public var id, title, sub, icon: String
    public var substrate: Substrate
    public var inputMethod: InputMethod

    public init(id: String, title: String, sub: String, icon: String, substrate: Substrate, inputMethod: InputMethod) {
        self.id = id
        self.title = title
        self.sub = sub
        self.icon = icon
        self.substrate = substrate
        self.inputMethod = inputMethod
    }
}

/// What a draft is built from: one of your trackers, or a kind from scratch.
public enum DraftSource: String, Sendable, Codable { case tracker, scratch }
/// Who a draft is for: a public challenge, or a private group.
public enum DraftWhere: String, Sendable, Codable { case `public`, group }

/// Start something together, as it is set up (`emptyDraft`).
public struct ChallengeDraft: Sendable, Hashable, Codable {
    public var source: DraftSource?
    public var trackerUri: String?
    /// A `ScratchKind`'s id.
    public var kind: String?
    public var unit: String
    /// The field's text through `jsNumber`; read truncated and held to 0…6.
    public var scale: Double
    /// A scratch amount's Measures, or nil for free text.
    public var dimension: String?
    /// A `WinOption`'s id.
    public var win: String?
    /// The target as it is typed: hours for time.
    public var target: String
    public var name: String
    /// Day keys.
    public var start: String
    public var end: String
    public var `where`: DraftWhere
    /// The space URI of the group it is for; nil with `groupName` for a new one.
    public var group: String?
    public var groupName: String
    public var invitees: [Mention]
    public var takePart: Bool

    public init(source: DraftSource? = nil, trackerUri: String? = nil, kind: String? = nil, unit: String = "",
                scale: Double = 0, dimension: String? = nil, win: String? = nil, target: String = "", name: String = "",
                start: String, end: String, `where`: DraftWhere = .public, group: String? = nil, groupName: String = "",
                invitees: [Mention] = [], takePart: Bool = true) {
        self.source = source
        self.trackerUri = trackerUri
        self.kind = kind
        self.unit = unit
        self.scale = scale
        self.dimension = dimension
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

/// The metric a draft counts, from the tracker it is built from or the kind
/// picked from scratch.
public struct DraftMetric: Sendable, Hashable {
    public var substrate: Substrate
    public var inputMethod: String?
    public var unit: String
    /// 0…6.
    public var scale: Int
    public var rating: RatingDef?
    /// Set only when it measures; `unit` and `scale` are then its base's.
    public var dimension: String?
    /// "workout" for one built from a workout, and the sport it stores. Only
    /// the words read these: the template carries the record's own.
    public var entryMode: String?
    public var sport: String?

    public init(substrate: Substrate, inputMethod: String? = nil, unit: String = "", scale: Int = 0, rating: RatingDef? = nil,
                dimension: String? = nil, entryMode: String? = nil, sport: String? = nil) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.unit = unit
        self.scale = scale
        self.rating = rating
        self.dimension = dimension
        self.entryMode = entryMode
        self.sport = sport
    }
}

/// How a target is typed: hours for time, a whole count of entries, else an amount.
public enum TargetKind: String, Sendable { case amount, hours, count }

/// How an amount target is typed. `decimals` nil is the field's own.
public struct MetricTarget: Sendable, Hashable {
    public var unit: String
    public var step: Double
    public var decimals: Int?

    public init(unit: String, step: Double, decimals: Int? = nil) {
        self.unit = unit
        self.step = step
        self.decimals = decimals
    }
}

/// One way it can be won.
public struct WinOption: Sendable, Hashable, Identifiable {
    /// `most`, `reach`, `daily` or `average`.
    public var id: String
    public var title: String
    public var description: String

    public init(id: String, title: String, description: String) {
        self.id = id
        self.title = title
        self.description = description
    }
}

/// The steps of the flow.
public enum DraftStep: String, Sendable, CaseIterable { case what, rules, who }
/// The control a draft's problem belongs to.
public enum DraftField: String, Sendable { case source, tracker, kind, win, target, name, start, end, group }

/// The first thing stopping a draft, with the control to mark and focus.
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

/// The checkbox for taking part as you make it.
public struct TakePart: Sendable, Hashable {
    public var label: String
    public var description: String

    public init(label: String, description: String = "") {
        self.label = label
        self.description = description
    }
}

/// What the store's `createChallenge` takes.
public struct ChallengeFields: Sendable, Hashable {
    public var name: String
    public var substrate: Substrate
    public var startDate: String?
    public var endDate: String?
    public var goal: JSONObject?
    public var template: JSONObject
    public var icon: String?
    public var allowlist: [String]?

    public init(name: String, substrate: Substrate, startDate: String? = nil, endDate: String? = nil,
                goal: JSONObject? = nil, template: JSONObject, icon: String? = nil, allowlist: [String]? = nil) {
        self.name = name
        self.substrate = substrate
        self.startDate = startDate
        self.endDate = endDate
        self.goal = goal
        self.template = template
        self.icon = icon
        self.allowlist = allowlist
    }

    /// The record's fields; one that isn't set is absent.
    public var json: JSONObject {
        var out: JSONObject = ["name": .string(name), "substrate": .string(substrate.rawValue), "template": .object(template)]
        out["startDate"] = startDate.map(JSONValue.string)
        out["endDate"] = endDate.map(JSONValue.string)
        out["goal"] = goal.map(JSONValue.object)
        out["icon"] = icon.map(JSONValue.string)
        out["allowlist"] = allowlist.map { .array($0.map(JSONValue.string)) }
        return out
    }

    /// The fields read as a challenge, for its rule in words.
    public var asValue: ChallengeValue { ChallengeValue(raw: json) }
}

public extension Groups {
    /// The most characters (code points) a challenge's name keeps.
    static let nameMax = 100

    /// What a challenge can count from scratch: the kinds a race or a streak
    /// makes sense for.
    static let scratchKinds: [ScratchKind] = [
        ScratchKind(id: "amount", title: "An amount", sub: "Km run, pages read", icon: "amount", substrate: .number, inputMethod: .value),
        ScratchKind(id: "count", title: "A count", sub: "Glasses, push-ups", icon: "count", substrate: .number, inputMethod: .counter),
        ScratchKind(id: "yesno", title: "Yes or no", sub: "Meditated, no sugar", icon: "yesNo", substrate: .number, inputMethod: .toggle),
        ScratchKind(id: "time", title: "Time spent", sub: "Reading, practice", icon: "time", substrate: .time, inputMethod: .clock),
        ScratchKind(id: "notes", title: "Entries", sub: "Books finished, walks", icon: "notes", substrate: .list, inputMethod: .note),
    ]

    /// Your trackers a challenge can be built from: in use, and a challenge's
    /// substrate. One that fills itself in from another app (Books, teal.fm
    /// plays) is an amount like any other, so it starts a challenge as it joins
    /// one (D-31); `sourceNote` says what others do.
    static func sourceTrackers(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { t in !t.isReadOnly && t.substrate.map(Challenge.substrates.contains) == true }
    }

    /// What the picked tracker doesn't pass on, or "": a template carries no
    /// connection, so a copy of one that fills itself in is logged by hand.
    static func sourceNote(_ t: TrackerRef?) -> String {
        Connections.hasConnection(t) ? "Anyone who joins with a new tracker logs it by hand." : ""
    }

    /// The metric a draft counts; nil until one is chosen. A measured one names
    /// its `dimension`, with the dimension's base unit and scale (what the
    /// template stores, so no viewer changes it).
    static func metricOf(_ d: ChallengeDraft?, trackers: [TrackerRef]) -> DraftMetric? {
        switch d?.source {
        case .tracker?:
            guard let uri = d?.trackerUri, let t = trackers.first(where: { $0.uri == uri }), let substrate = t.substrate else {
                return nil
            }
            let unit = t.value["unit"]
            var out = DraftMetric(substrate: substrate, inputMethod: t.inputMethod?.rawValue,
                                  unit: jsTruthy(unit) ? JSText.trim(jsString(unit)) : "", scale: clamp6(t.value["scale"]),
                                  rating: t.value["rating"]?.objectValue.map(RatingDef.init(raw:)))
            if let measure = Figures.measureFor(FigureHolder(t)) { out.measure(measure.dimension) }
            // A workout's count reads in its sport's nouns ("Most runs").
            if Workout.isWorkout(t) {
                out.entryMode = "workout"
                out.sport = Workout.storedSportOf(t)
            }
            return out
        case .scratch?:
            guard let d, let kind = scratchKinds.first(where: { $0.id == d.kind }) else { return nil }
            var out = DraftMetric(substrate: kind.substrate, inputMethod: kind.inputMethod.rawValue)
            // Only an amount measures; a counter never does.
            if kind.inputMethod == .value, let dimension = MeasureDimension.named(d.dimension) {
                out.measure(dimension)
                return out
            }
            if kind.inputMethod == .value || kind.inputMethod == .counter { out.unit = JSText.trim(d.unit) }
            if kind.inputMethod == .value { out.scale = clamp6(.double(d.scale)) }
            return out
        case nil:
            return nil
        }
    }

    /// How it can be won. A project ranks by steps done and has no choice.
    static func winOptions(_ m: DraftMetric?, viewer: UnitsViewer) -> [WinOption] {
        winIDs(m).map { id in
            switch id {
            case "daily":
                return WinOption(id: id, title: "Every day", description: "The longest run of days wins.")
            case "average":
                return WinOption(id: id, title: "Highest average", description: "The best average wins.")
            case "reach":
                return WinOption(id: id, title: "Reach a target",
                                 description: "Everyone aims for the same figure; the board shows who is closest.")
            default:
                if m?.isToggle == true {
                    return WinOption(id: id, title: "Most days", description: "The most days done wins.")
                }
                return WinOption(id: id, title: m?.mostWords(viewer) ?? "", description: "The biggest total wins.")
            }
        }
    }

    /// The options' ids, which no viewer changes.
    private static func winIDs(_ m: DraftMetric?) -> [String] {
        guard let m, m.substrate != .project else { return [] }
        if m.isToggle { return ["daily", "most"] }
        if m.substrate == .number, m.inputMethod == "rating" { return ["average", "daily"] }
        return ["most", "reach", "daily"]
    }

    /// What a target is typed in.
    static func targetKind(_ m: DraftMetric?) -> TargetKind {
        guard let m else { return .amount }
        return m.substrate == .time ? .hours : m.countsEntries ? .count : .amount
    }

    /// How an amount target is typed: a measured metric in the viewer's unit at
    /// its places ("km", 0.1, 2), a free-text one in its own unit, a step of
    /// its scale (at most 2 places).
    static func metricTarget(_ m: DraftMetric?, viewer: UnitsViewer) -> MetricTarget {
        if let spec = m?.spec {
            return MetricTarget(unit: Figures.figureUnit(spec, viewer: viewer), step: Figures.figureStep(spec, viewer: viewer),
                                decimals: Figures.figureDecimals(spec, viewer: viewer))
        }
        let scale = m?.scale ?? 0
        return MetricTarget(unit: m?.unit ?? "", step: scale == 0 ? 1 : 1 / Scale.pow10[min(scale, 2)])
    }

    /// The places a target is kept to, which a typed one is read by.
    private static func targetPlaces(_ m: DraftMetric, viewer: UnitsViewer) -> Int {
        if m.substrate == .time { return 2 }
        if m.countsEntries { return 0 }
        return m.spec.map { Figures.figureDecimals($0, viewer: viewer) } ?? m.scale
    }

    /// The challenge's goal for a win (the shared `#goal`, scaled at the
    /// metric's scale, time in seconds). `target` is what was typed, read by the
    /// viewer's `locale`: hours for time, the viewer's unit for a measured
    /// amount. No target, one that isn't above 0 or one past what a record can
    /// hold stores 0.
    static func goalForWin(_ win: String?, _ m: DraftMetric?, target: String? = nil, viewer: UnitsViewer,
                           locale: Locale) -> JSONObject? {
        guard let m, let win, !win.isEmpty else { return nil }
        if win == "daily" { return ["type": "streak", "cadence": ["frequency": "daily"]] }
        if win == "average" { return ["type": "reach", "basis": "value", "aggregation": "mean", "direction": "increase"] }
        var goal: JSONObject
        if m.countsEntries {
            goal = ["type": "reach", "basis": "count"]
        } else {
            goal = ["type": "reach", "aggregation": "sum", "direction": "increase"]
            if m.substrate != .time { goal["basis"] = "value" }
        }
        guard win == "reach" else { return goal }
        let typed = target.map { typedNumber($0, locale: locale, places: targetPlaces(m, viewer: viewer)) } ?? 0
        var stored: Int?
        if typed.isFinite, typed > 0 {
            if m.substrate == .time {
                stored = toStored(typed * 3600)
            } else if m.countsEntries {
                stored = toStored(typed.rounded(.towardZero))
            } else if let spec = m.spec {
                stored = Figures.displayToStoredNumber(spec, typed, viewer: viewer)
            } else {
                stored = toStored(typed, scale: m.scale)
            }
        }
        goal["targetValue"] = .int(stored ?? 0)
        return goal
    }

    /// The template a challenge from scratch stores, what a joiner's copy is
    /// built from. A measured one names its dimension with the base unit and
    /// scale, never a pin.
    static func scratchTemplate(_ m: DraftMetric?) -> JSONObject {
        guard let m else { return [:] }
        var out: JSONObject = [:]
        out["inputMethod"] = m.inputMethod.map(JSONValue.string)
        guard m.substrate == .number else { return out }
        if !m.unit.isEmpty { out["unit"] = .string(m.unit) }
        if m.scale != 0 { out["scale"] = .int(m.scale) }
        out["dimension"] = m.dimension.map(JSONValue.string)
        return out
    }

    /// A start and an end for a new challenge: today to 29 days on (30 days).
    static func defaultDates(now: Date, cal: JSCalendar) -> (start: String, end: String) {
        let p = cal.parts(of: now)
        return (cal.dayKey(now), cal.dayKey(cal.make(p.year, p.month0, p.day + 29)))
    }

    /// An empty draft for Start something together.
    static func emptyDraft(now: Date, cal: JSCalendar) -> ChallengeDraft {
        let dates = defaultDates(now: now, cal: cal)
        return ChallengeDraft(start: dates.start, end: dates.end)
    }

    /// What a target counted in entries, or in a number with no decimals, has
    /// to be.
    static let wholeTarget = "The target is a whole number, 1 or more."

    /// What stops a target the goal can't hold, or "": one with no decimals is
    /// whole, so 2.5 never becomes 3, and nothing is stored as 0, a target of
    /// nothing.
    static func targetProblem(_ m: DraftMetric?, _ target: String, viewer: UnitsViewer, locale: Locale) -> String {
        let n = typedNumber(target, locale: locale, places: m.map { targetPlaces($0, viewer: viewer) } ?? 0)
        guard n > 0 else { return "Set a target above 0." }
        guard let m else { return "" }
        if m.countsEntries || (m.substrate == .number && m.dimension == nil && m.scale == 0) {
            return n.isFinite && n == n.rounded(.towardZero) ? "" : wholeTarget
        }
        let goal = goalForWin("reach", m, target: target, viewer: viewer, locale: locale)
        return (goal?["targetValue"]).map(jsNumber) ?? 0 > 0 ? "" : "Set a target above 0."
    }

    /// The first thing stopping the draft, with the control it belongs to, so
    /// the screen can mark and focus it and say the same words in its foot. A
    /// nil `step` checks every one. `locale` is the viewer's, which the target
    /// is read by.
    static func draftProblem(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil,
                             cal: JSCalendar, viewer: UnitsViewer, locale: Locale) -> DraftProblem? {
        let m = metricOf(d, trackers: trackers)
        if step == nil || step == .what {
            func at(_ field: DraftField, _ message: String) -> DraftProblem { DraftProblem(step: .what, field: field, message: message) }
            guard let source = d?.source else { return at(.source, "Pick what it counts.") }
            if m == nil { return source == .tracker ? at(.tracker, "Pick one of your trackers.") : at(.kind, "Pick what it counts.") }
        }
        if step == nil || step == .rules {
            func at(_ field: DraftField, _ message: String) -> DraftProblem { DraftProblem(step: .rules, field: field, message: message) }
            let wins = winIDs(m)
            if !wins.isEmpty, !wins.contains(where: { $0 == d?.win }) { return at(.win, "Pick how it’s won.") }
            let short = d?.win == "reach" ? targetProblem(m, d?.target ?? "", viewer: viewer, locale: locale) : ""
            if !short.isEmpty { return at(.target, short) }
            if JSText.trim(d?.name ?? "").isEmpty { return at(.name, "Give it a name.") }
            let start = d?.start ?? "", end = d?.end ?? ""
            if JSEpoch.isoDay(start) == nil { return at(.start, "Pick a start and an end.") }
            if JSEpoch.isoDay(end) == nil { return at(.end, "Pick a start and an end.") }
            if Analytics.precedes(end, start) { return at(.end, "The end is before the start.") }
            if Analytics.precedes(end, cal.dayKey(now)) { return at(.end, "The end has already passed.") }
        }
        if step == nil || step == .who, let d, d.where == .group, (d.group ?? "").isEmpty, JSText.trim(d.groupName).isEmpty {
            return DraftProblem(step: .who, field: .group, message: "Name the new group, or pick one.")
        }
        return nil
    }

    /// Why the draft can't be made yet, in a sentence, or ''.
    static func draftBlocker(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], now: Date, step: DraftStep? = nil,
                             cal: JSCalendar, viewer: UnitsViewer, locale: Locale) -> String {
        draftProblem(d, trackers: trackers, now: now, step: step, cal: cal, viewer: viewer, locale: locale)?.message ?? ""
    }

    /// The space a tracker is in, `''` read as none.
    private static func home(_ t: TrackerRef, _ spaceOf: (TrackerRef) -> String?) -> String? {
        spaceOf(t).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Can the tracker it is built from count for it as it is? It has to live
    /// where the challenge will (the leak rule: the same repo), and a public
    /// challenge's board shows its totals, so it has to be public too (D-3).
    /// Otherwise the maker takes part with a new tracker set up the same way.
    static func bindsAsIs(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool {
        guard let t else { return false }
        let at = home(t, spaceOf)
        if let d, d.where == .group { return !(d.group ?? "").isEmpty && at == d.group }
        return at == nil && Units.isString(t.value["visibility"], "public")
    }

    /// Taking part as you make it, for the checkbox.
    static func takePartWords(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> TakePart {
        let raw = t?.value["name"]
        let trimmed = jsTruthy(raw) ? JSText.trim(jsString(raw)) : ""
        let name = trimmed.isEmpty ? "your tracker" : trimmed
        if bindsAsIs(t, d, spaceOf: spaceOf) { return TakePart(label: "Take part, counting \(name)") }
        let label = "Take part with a tracker set up for it"
        guard let t else { return TakePart(label: label) }
        let group = d?.where == .group
        // The copy of one that fills itself in doesn't (`sourceNote`).
        let how = Connections.hasConnection(t) ? "you log by hand" : "set up the same way"
        if home(t, spaceOf) != nil {
            return TakePart(label: label, description: "\(name) is in a private space, so a new one \(how) counts for you\(group ? " in the group" : "").")
        }
        if group {
            return TakePart(label: label, description: "\(name) isn’t in the group, so a new one \(how) counts for you there.")
        }
        // Not in a space and not binding to a public challenge: it isn't public.
        return TakePart(label: label, description: "\(name) is off your profile, so a new public one \(how) counts for you.")
    }

    /// Does starting it copy a private tracker's setup somewhere it isn't? A
    /// tracker in a space (its unit, choices, steps or fields and its icon
    /// become the challenge's template) built into a public challenge, or a
    /// group other than its own.
    static func setupLeaves(_ t: TrackerRef?, _ d: ChallengeDraft?, spaceOf: (TrackerRef) -> String?) -> Bool {
        guard let t, let at = home(t, spaceOf) else { return false }
        return !(d?.where == .group && d?.group == at)
    }

    /// The `createChallenge` fields for a draft; nil until it counts something.
    /// The invitees become a public challenge's allowlist, with you on it: the
    /// board counts only the people named there. A group is its members.
    /// `locale` is the viewer's, which the target is read by.
    static func challengeFields(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], myDid: String? = nil,
                                viewer: UnitsViewer, locale: Locale) -> ChallengeFields? {
        guard let d, let m = metricOf(d, trackers: trackers) else { return nil }
        var out = ChallengeFields(name: JSText.scalarPrefix(JSText.trim(d.name), nameMax), substrate: m.substrate,
                                  startDate: dayIso(d.start), endDate: dayIso(d.end), template: scratchTemplate(m))
        if m.substrate != .project { out.goal = goalForWin(d.win, m, target: d.target, viewer: viewer, locale: locale) }
        if d.source == .tracker {
            let t = trackers.first { $0.uri == d.trackerUri }
            out.template = Challenge.templateFromTracker(t)
            out.icon = Analytics.truthyString(t?.value["icon"])
        }
        guard d.where != .group else { return out }
        var seen: Set<String> = []
        let dids = d.invitees.map(\.did).filter { !$0.isEmpty && seen.insert($0).inserted }
        guard !dids.isEmpty else { return out }
        if let myDid, !myDid.isEmpty, !seen.contains(myDid) {
            out.allowlist = [myDid] + dids
        } else {
            out.allowlist = dids
        }
        return out
    }

    /// The rule a draft would print ("Most km in October"), for the summary as
    /// you set it up; '' until it counts something.
    static func draftRule(_ d: ChallengeDraft?, trackers: [TrackerRef] = [], words: DateWords, cal: JSCalendar,
                          viewer: UnitsViewer) -> String {
        guard let fields = challengeFields(d, trackers: trackers, viewer: viewer, locale: words.locale) else { return "" }
        return ruleLine(fields.asValue, words: words, cal: cal, viewer: viewer)
    }
}

private extension DraftMetric {
    var isToggle: Bool { substrate == .number && inputMethod == "toggle" }
    var countsEntries: Bool { substrate == .list || substrate == .dataset }

    /// A measured metric as the bare spec the figures read: no uri, so the
    /// viewer's own system and never a pin.
    var spec: FigureHolder? {
        dimension.map { FigureHolder(uri: nil, value: ["inputMethod": "value", "dimension": .string($0)]) }
    }

    /// Counts in a dimension: its base unit and scale.
    mutating func measure(_ d: MeasureDimension) {
        dimension = d.rawValue
        unit = d.base
        scale = d.scale
    }

    /// "Most km", "Most time", "Most runs".
    func mostWords(_ viewer: UnitsViewer) -> String {
        if substrate == .time { return "Most time" }
        if substrate == .list { return "Most entries" }
        if substrate == .dataset {
            var holder: JSONObject = [:]
            holder["entryMode"] = entryMode.map(JSONValue.string)
            holder["sport"] = sport.map(JSONValue.string)
            return Workout.sportOf(WorkoutSubject(jsObject: holder)).map { "Most \($0.plural)" } ?? "Most rows"
        }
        let unit = spec.map { Figures.figureUnit($0, viewer: viewer) } ?? unit
        return unit.isEmpty ? "Most in total" : "Most \(unit)"
    }
}
