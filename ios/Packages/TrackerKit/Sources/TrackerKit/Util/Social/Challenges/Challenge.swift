// The challenge model (docs/ios/port/06-utils-social.md §2.23, §3.6; vectors
// §5.15; `src/utils/challenge.js`): how a challenge ranks people, where it is
// in its window, one person's standing in it, the template a joiner's tracker
// is cloned from, and which of your own trackers can count for it as they are
// (D-3).
//
// A challenge carries a `substrate`, an optional `goal` (the trackers' own
// shape) and a `template` (the metric: input method, unit, scale, columns).
// Everyone is measured by the same `GoalEngine` the trackers use, against the
// challenge's goal, over the days of its window alone.
//
// THE PRIVACY GATES. A tracker whose goal column (or a total reading one) is
// private never scores: `progress` answers a stopped status, with no figure in
// it, before it reads a single entry (P8.3, D-26), and `compatibleTrackers`
// never offers one. A public challenge takes only a public tracker in no
// space, and one in a group's space only a tracker of that same space (the
// leak rule: a participant record never names a record from another repo). A
// template never carries a column's `visibility`, an owner's pin
// (`unitOverride`) or a tracker's metrics.
//
// TWO LIFECYCLES (fact 5). `lifecycle` here compares instants: a stored day
// with no time ends at UTC midnight. `Groups.phaseOf` compares local days, so
// a challenge runs all of its last day. Both are used, each where the web uses
// it; don't unify them.
//
// RAW READS. Template keys copy as they are stored, a `null` included, and an
// unknown sport, input method or aggregation compares as the string it is.

import Foundation

/// Where a challenge is in its window.
public enum ChallengeLifecycle: String, Sendable, Codable, CaseIterable {
    case upcoming, active, ended

    /// `LIFECYCLE_LABEL`.
    public var label: String {
        switch self {
        case .upcoming: "Upcoming"
        case .active: "Active"
        case .ended: "Ended"
        }
    }
}

/// `metricFor`'s answer: the metric a challenge is built around.
public struct ChallengeMetric: Sendable, Hashable {
    public var substrate: String?
    public var inputMethod: String?
    /// A workout's: `"workout"`, and the sport it stores (one the app doesn't
    /// know included).
    public var entryMode: String?
    public var sport: String?
    /// 0…6.
    public var scale: Double
    public var unit: String
    public var rating: RatingDef?
    public var fields: [JSONValue]
    public var rollups: [JSONValue]
    /// Set only when it measures: `unit` and `scale` are then the dimension's
    /// base ones, whatever the source says.
    public var dimension: String?

    public init(substrate: String? = nil, inputMethod: String? = nil, entryMode: String? = nil, sport: String? = nil,
                scale: Double = 0, unit: String = "", rating: RatingDef? = nil, fields: [JSONValue] = [],
                rollups: [JSONValue] = [], dimension: String? = nil) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.entryMode = entryMode
        self.sport = sport
        self.scale = scale
        self.unit = unit
        self.rating = rating
        self.fields = fields
        self.rollups = rollups
        self.dimension = dimension
    }

    /// The JS object, for the figure helpers (`FigureHolder(jsObject:)`): a
    /// key the JS leaves out is absent, one it sets to null is null.
    public var json: JSONObject {
        var out: JSONObject = [
            "inputMethod": inputMethod.map(JSONValue.string) ?? .null,
            "scale": JSONValue.safeInt(scale).map(JSONValue.int) ?? .double(scale),
            "unit": .string(unit),
            "rating": rating?.json ?? .null,
            "fields": .array(fields),
            "rollups": .array(rollups),
        ]
        out["substrate"] = substrate.map(JSONValue.string)
        out["entryMode"] = entryMode.map(JSONValue.string)
        out["sport"] = sport.map(JSONValue.string)
        out["dimension"] = dimension.map(JSONValue.string)
        return out
    }
}

/// `metricFor`'s `draft`: a tracker being made, its config still the form's.
public struct ChallengeMetricDraft: Sendable, Hashable {
    public var substrate: String?
    public var inputMethod: String?
    public var config: JSONObject

    public init(substrate: String? = nil, inputMethod: String? = nil, config: JSONObject = [:]) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.config = config
    }
}

/// One person in a challenge, for `Challenge.rankParticipants`.
public struct ParticipantRow: Sendable, Hashable, Identifiable {
    public var id: String
    /// nil while their entries aren't read.
    public var status: GoalStatus?

    public init(id: String, status: GoalStatus? = nil) {
        self.id = id
        self.status = status
    }
}

/// What a create draft shows `templateFromDraft`: the four fields it sets
/// before it serializes one. 05's `TrackerDraft` conforms.
public protocol TemplateDraft: Sendable {
    var name: String { get set }
    var description: String { get set }
    var icon: String { get set }
    var visibility: TrackerVisibility? { get set }
}

public enum Challenge {
    // MARK: How it ranks, and when it runs

    /// `rankDescriptor(value)`: how a challenge ranks people, in a few words.
    /// A measured template's unit is the reader's ("Most km", "Most mi"): a
    /// bare spec has no owner, so nobody reads a pin.
    public static func rankDescriptor(_ v: ChallengeValue?, viewer: UnitsViewer) -> String {
        guard let v else { return "Shared" }
        if Units.isString(v.raw["substrate"], "project") { return "Most milestones" }
        let goal = v.raw["goal"]?.objectValue ?? [:]
        guard jsTruthy(goal["type"]) else { return "Track together" }
        let unit = Figures.figureUnit(FigureHolder(jsObject: template(v)), viewer: viewer)
        func words(_ first: String, _ fallback: String) -> String {
            JSText.trim("\(first) \(unit.isEmpty ? fallback : unit)")
        }
        switch goal["type"]?.stringValue {
        case "streak"?: return "Longest streak"
        case "reach"?: return Units.isString(goal["direction"], "decrease") ? words("Lowest", "") : words("Most", "progress")
        case "range"?: return "Best adherence"
        case "limit"?: return words("Least", "usage")
        default: return "Ranked by goal"
        }
    }

    /// `challengeLifecycle(value, now)`: by instants, as the web reads a
    /// stored datetime (a bare day is UTC midnight; one with no zone is local,
    /// so `cal` says where). A date that can't be read bounds nothing.
    public static func lifecycle(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> ChallengeLifecycle {
        let at = Double(JSEpoch.ms(now))
        if let start = JSDate.parseMs(v?.startDate, cal: cal), at < start { return .upcoming }
        if let end = JSDate.parseMs(v?.endDate, cal: cal), at > end { return .ended }
        return .active
    }

    // MARK: One person's standing

    /// `challengeProgressFor(challenge, tracker, entries)`: one person's
    /// standing, from the tracker they count and the entries they logged in
    /// the challenge's days. It scores you from the store and everyone else
    /// from a group space's records with the same engine.
    ///
    /// A tracker that can't count any more is STOPPED: a status with no
    /// figure and `stopped` set, answered before any entry is read
    /// (`stoppedWords` says why). The challenge's goal stands in for the
    /// tracker's own; with none, the tracker's own counts, over the
    /// challenge's days alone, never from the day the goal counts from
    /// (D-30). The tracker passed in is not changed.
    public static func progress(_ v: ChallengeValue?, tracker: TrackerRef?, entries: [EntryRef], now: Date,
                                engine: GoalEngine) -> GoalStatus? {
        guard let v, let tracker else { return nil }
        if let problem = FieldPrivacy.challengeCountProblem(tracker, goal: v.goal) {
            return stoppedStatus(v.goal, problem)
        }
        let start = dayText(v.raw["startDate"]) ?? "0000-00-00"
        let end = dayText(v.raw["endDate"]) ?? "9999-12-31"
        if tracker.substrate == .project { return projectStatus(tracker) }

        let within = entries.filter { e in
            guard case .string(let day)? = e.value["date"] else { return false }
            return !Analytics.precedes(day, start) && !Analytics.precedes(end, day)
        }
        var shim = tracker
        if let goal = v.goal, jsTruthy(goal.raw["type"]) {
            shim.value["goal"] = goal.json
        } else if var own = tracker.goal?.raw, jsTruthy(own["countFrom"]) || jsTruthy(own["startDate"]) {
            own["countFrom"] = nil
            own["startDate"] = nil
            shim.value["goal"] = .object(own)
        }
        return engine.deriveGoalStatus(shim, entries: within, now: now)
    }

    /// The first ten characters of a stored date; nil when there is none.
    private static func dayText(_ date: JSONValue?) -> String? {
        jsTruthy(date) ? JSText.utf16Prefix(jsString(date), 10) : nil
    }

    /// A project's milestones ticked by hand. A linked one takes its
    /// completion from another tracker, which may not be in the space at all.
    private static func projectStatus(_ tracker: TrackerRef) -> GoalStatus {
        let steps = tracker.value["milestones"]?.arrayValue ?? []
        let done = steps.count { jsTruthy($0.objectValue?["done"]) && !jsTruthy($0.objectValue?["trackerUri"]) }
        return GoalStatus(type: "project", met: !steps.isEmpty && done >= steps.count,
                          progress: steps.isEmpty ? nil : Double(done) / Double(steps.count),
                          current: Double(done), target: Double(steps.count), unit: "milestones",
                          label: "\(done) / \(steps.count) milestones")
    }

    /// The engine's shape for a tracker that stopped counting: no figure. The
    /// goal's `type` and `direction` echo as they are stored.
    private static func stoppedStatus(_ goal: Goal?, _ problem: ChallengeCountProblem) -> GoalStatus {
        GoalStatus(type: Analytics.truthyString(goal?.raw["type"]) ?? "none",
                   direction: Units.isNullish(goal?.raw["direction"]) ? nil : jsString(goal?.raw["direction"]),
                   label: "", indeterminate: true, stopped: problem)
    }

    /// `challengeStoppedWords(status, trackerName)`: why your tracker stopped
    /// counting, in one line; "" for any other status.
    public static func stoppedWords(_ status: GoalStatus?, trackerName: String?) -> String {
        guard let stopped = status?.stopped else { return "" }
        let label = JSText.trim(stopped.label.isEmpty ? stopped.key : stopped.label)
        let name = JSText.trim(trackerName ?? "")
        return "\(label.isEmpty ? "What it counts" : label) is private now, so "
            + "\(name.isEmpty ? "your tracker" : name) doesn’t count here."
    }

    /// `rankParticipants(rows)`: the furthest along first, rows with no
    /// progress last, ties in the order given.
    public static func rankParticipants<T>(_ rows: [T], progress: (T) -> Double?) -> [T] {
        rows.map { (row: $0, at: progress($0)) }
            .stableSorted { a, b in
                guard let mine = a.at else { return false }
                guard let theirs = b.at else { return true }
                return theirs - mine < 0
            }
            .map(\.row)
    }

    /// `rankParticipants` over rows that carry their status.
    public static func rankParticipants(_ rows: [ParticipantRow]) -> [ParticipantRow] {
        rankParticipants(rows) { $0.status?.progress }
    }

    // MARK: The template a joiner clones

    /// `TEMPLATE_KEYS`. A workout's template also carries `entryMode` and
    /// `sport`; `metrics` is deliberately not one (they are their owner's own
    /// figures, D-26).
    public static let templateKeys = ChallengeTemplate.templateKeys

    /// `CHALLENGE_SUBSTRATES`: what a new challenge may count. Games are left
    /// out: the challenge lexicon doesn't carry them.
    public static let substrates: [Substrate] = Substrate.allCases.filter { $0 != .game && $0.isChallengeEligible }

    /// `templateFromTracker(tracker)`: the template lifted off a tracker.
    public static func templateFromTracker(_ t: TrackerRef?) -> JSONObject {
        pickTemplate(t?.value ?? [:])
    }

    /// `templateFromDraft(draft, buildFields)`: the template of a tracker
    /// being made, through the one serializer a real tracker uses
    /// (`buildFields`, 05's `Drafts.buildFields` with its `now` and `system`),
    /// so a challenge and a tracker never describe one metric two ways.
    public static func templateFromDraft<Draft: TemplateDraft>(_ draft: Draft,
                                                               buildFields: (Draft) -> JSONObject) -> JSONObject {
        var d = draft
        if d.name.isEmpty { d.name = " " }
        d.description = ""
        d.visibility = .public
        return pickTemplate(buildFields(d))
    }

    /// `buildTemplate({ tracker })`: a tracker's template and its `icon` when
    /// it has one (the lexicon's `#template` doesn't declare it;
    /// `joinChallengeByClone` reads it).
    public static func buildTemplate(tracker: TrackerRef) -> JSONObject {
        var out = templateFromTracker(tracker)
        if let icon = tracker.value["icon"], jsTruthy(icon) { out["icon"] = icon }
        return out
    }

    /// `buildTemplate({ challenge })`: the stored template as it is, the
    /// metric being fixed once a challenge is made; an older one's column
    /// visibility never rides along. nil when it stores none.
    public static func buildTemplate(challenge: ChallengeRef) -> JSONObject? {
        guard var t = challenge.value["template"]?.objectValue else { return nil }
        if let fields = t["fields"]?.arrayValue { t["fields"] = FieldPrivacy.stripForTemplate(fields).map(JSONValue.array) }
        return t
    }

    /// `buildTemplate({ tracker, challenge, draft, icon }, buildFields)`: the
    /// template a new or edited challenge stores, from the first of the three
    /// there is.
    public static func buildTemplate<Draft: TemplateDraft>(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil,
                                                           draft: Draft, icon: String = "",
                                                           buildFields: (Draft) -> JSONObject) -> JSONObject? {
        if let tracker { return buildTemplate(tracker: tracker) }
        if let challenge { return buildTemplate(challenge: challenge) }
        var d = draft
        d.icon = icon
        return templateFromDraft(d, buildFields: buildFields)
    }

    private static func pickTemplate(_ v: JSONObject) -> JSONObject {
        var tpl: JSONObject = [:]
        for key in templateKeys { tpl[key] = v[key] }
        // A dimension only where it measures: an amount, not a count of
        // another app's records. The pins stay the owner's.
        if tpl["dimension"] != nil,
           !(Units.isDimension(tpl["dimension"]?.stringValue) && Figures.isMeasured(FigureHolder(jsObject: v))) {
            tpl["dimension"] = nil
        }
        for key in ["fields", "rollups"] {
            if case .array(let list)? = tpl[key] { tpl[key] = .array(list.map(unpinned)) }
        }
        if case .array(let fields)? = tpl["fields"] {
            tpl["fields"] = FieldPrivacy.stripForTemplate(fields).map(JSONValue.array)
        }
        return tpl.merging(workoutKeys(WorkoutSubject(jsObject: v))) { _, workout in workout }
    }

    /// A column or total without its owner's pin.
    private static func unpinned(_ x: JSONValue) -> JSONValue {
        guard case .object(var o) = x, o["unitOverride"] != nil else { return x }
        o["unitOverride"] = nil
        return .object(o)
    }

    /// The keys that make a template or a metric read as a workout's; none for
    /// anything else (a cricket game's `entryMode` never rides).
    private static func workoutKeys(_ t: WorkoutSubject) -> JSONObject {
        guard Workout.isWorkout(t) else { return [:] }
        var out: JSONObject = ["entryMode": "workout"]
        out["sport"] = Workout.storedSportOf(t).map(JSONValue.string)
        return out
    }

    private static func template(_ v: ChallengeValue) -> JSONObject {
        v.raw["template"]?.objectValue ?? [:]
    }

    // MARK: The metric a challenge is built around

    /// The column types a total may read (a toggle counts as 0 or 1).
    private static let numericTypes = ["number", "rating", "duration", "toggle"]

    /// `metricFor({ tracker, challenge, draft }, serializers)`: the metric of
    /// the first of the three there is: a tracker, a stored challenge, or a
    /// draft from scratch. A draft's columns and totals go through the two
    /// serializers (05's, passed in; without them the draft's rows are used as
    /// they are); `serializeRollups` gets the totals, the numeric columns'
    /// keys and the serialized columns.
    public static func metric(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil,
                              draft: ChallengeMetricDraft? = nil,
                              serializeFields: (([JSONValue]) -> [JSONValue])? = nil,
                              serializeRollups: (([JSONValue], [String], [JSONValue]) -> [JSONValue]?)? = nil)
        -> ChallengeMetric {
        if let tracker {
            return metric(substrate: tracker.substrate?.rawValue, holder: tracker.value,
                          dimension: Figures.measureFor(FigureHolder(tracker))?.dimension.rawValue)
        }
        if let challenge {
            let substrate = challenge.value["substrate"]?.stringValue
            let tpl = challenge.value["template"]?.objectValue ?? [:]
            let measured = substrate == "number" ? Figures.measureFor(FigureHolder(jsObject: tpl)) : nil
            return metric(substrate: substrate, holder: tpl, dimension: measured?.dimension.rawValue)
        }
        let d = draft ?? ChallengeMetricDraft(), cfg = d.config
        let given = cfg["fields"]?.arrayValue ?? []
        let fields = serializeFields?(given) ?? given
        let numericKeys = fields.compactMap { f -> String? in
            guard let type = f.objectValue?["type"]?.stringValue, numericTypes.contains(type) else { return nil }
            return f.objectValue?["key"]?.stringValue
        }
        let rollups = cfg["rollups"]?.arrayValue ?? []
        var subject: JSONObject = ["config": .object(cfg)]
        subject["substrate"] = d.substrate.map(JSONValue.string)
        let workout = d.substrate == "dataset" ? workoutKeys(WorkoutSubject(jsObject: subject)) : [:]
        let out = ChallengeMetric(
            substrate: d.substrate, inputMethod: d.inputMethod, entryMode: workout["entryMode"]?.stringValue,
            sport: workout["sport"]?.stringValue, scale: clampScale(cfg["scale"]),
            unit: Analytics.truthyString(cfg["unit"]) ?? "", rating: cfg["rating"].flatMap(RatingDef.init(json:)),
            fields: fields,
            rollups: serializeRollups.map { $0(rollups, numericKeys, fields) ?? [] } ?? rollups)
        let dimension = cfg["dimension"]?.stringValue
        return measured(out, d.inputMethod == "value" && Units.isDimension(dimension) ? dimension : nil)
    }

    /// A record's metric: `holder` is a tracker's value or a stored template.
    private static func metric(substrate: String?, holder v: JSONObject, dimension: String?) -> ChallengeMetric {
        let workout = substrate == "dataset" ? workoutKeys(WorkoutSubject(jsObject: v)) : [:]
        return measured(ChallengeMetric(
            substrate: substrate, inputMethod: Analytics.truthyString(v["inputMethod"]),
            entryMode: workout["entryMode"]?.stringValue, sport: workout["sport"]?.stringValue,
            scale: clampScale(v["scale"]), unit: Analytics.truthyString(v["unit"]) ?? "",
            rating: v["rating"].flatMap(RatingDef.init(json:)), fields: v["fields"]?.arrayValue ?? [],
            rollups: v["rollups"]?.arrayValue ?? []), dimension)
    }

    /// `out` in the dimension's base unit and scale. No pick, so the system
    /// asked for doesn't matter.
    private static func measured(_ out: ChallengeMetric, _ dimension: String?) -> ChallengeMetric {
        guard let dimension, let base = Units.measureFields(dimension, picked: nil, system: .metric) else { return out }
        var m = out
        m.scale = base["scale"]?.doubleValue ?? 0
        m.unit = base["unit"]?.stringValue ?? ""
        m.dimension = dimension
        return m
    }

    /// `Math.max(0, Math.min(6, Number(s) || 0))`: a fraction stays one.
    private static func clampScale(_ s: JSONValue?) -> Double {
        max(0, min(6, Analytics.numberOr0(s)))
    }

    // MARK: Joining with a tracker you already have (D-3)

    /// `goalAggregation(goal, substrate)`: how a reach combines a tracker's
    /// values; nil for any other goal, or one the app doesn't know. A list, a
    /// game and a count of rows always sum.
    public static func goalAggregation(_ goal: Goal?, substrate: String?) -> GoalAggregation? {
        goalAggregationText(goal, substrate: substrate).flatMap(GoalAggregation.init(rawValue:))
    }

    /// `goalAggregation` as the string it stores.
    static func goalAggregationText(_ goal: Goal?, substrate: String?) -> String? {
        guard let g = goal?.raw, Units.isString(g["type"], "reach") else { return nil }
        if substrate == "list" || substrate == "game" || Units.isString(g["basis"], "count") { return "sum" }
        return Analytics.truthyString(g["aggregation"]) ?? "latest"
    }

    /// Input methods that write the same kind of figure: a counter and a value
    /// each write an amount a day, every list input one per entry.
    private static let inputFamilies = [
        "toggle": "yes-no", "counter": "amount", "value": "amount",
        "timer": "amount",  // the retired number input, read as a value
        "rating": "rating", "clock": "clock", "note": "entries", "composer": "entries", "choice": "entries",
        "form": "form", "scorecard": "scorecard",
    ]

    /// The input a record without one is read as.
    private static let defaultInputs = ["number": "value", "time": "clock", "list": "note", "dataset": "form",
                                        "game": "scorecard"]

    private static func inputFamily(_ method: JSONValue?, _ substrate: String) -> String? {
        guard let m = Analytics.truthyString(method) ?? defaultInputs[substrate] else { return nil }
        return inputFamilies[m] ?? m
    }

    /// `${min}..${max}` of a rating, 1 to 5 where it doesn't say.
    private struct RatingSpan: Equatable {
        var min: Double
        var max: Double

        init(_ rating: JSONValue?) {
            func bound(_ v: JSONValue?, _ fallback: Double) -> Double {
                let n = v.map { jsNumber($0) } ?? .nan
                return n.isFinite ? n : fallback
            }
            min = bound(rating?.objectValue?["min"], 1)
            max = bound(rating?.objectValue?["max"], 5)
        }
    }

    private static func unitKey(_ u: JSONValue?) -> String {
        GoalText.jsLowerCase(JSText.trim(Analytics.truthyString(u) ?? ""))
    }

    private static func sameUnitAndScale(_ a: JSONObject, _ b: JSONObject) -> Bool {
        JSText.utf8Equal(unitKey(a["unit"]), unitKey(b["unit"])) && clampScale(a["scale"]) == clampScale(b["scale"])
    }

    private static func columnType(_ f: JSONObject) -> String {
        Analytics.truthyString(f["type"]) ?? "number"
    }

    /// What a number column measures, nil for a free-text one.
    private static func columnDimension(_ f: JSONObject) -> String? {
        guard columnType(f) == "number", let d = f["dimension"]?.stringValue, Units.isDimension(d) else { return nil }
        return d
    }

    /// Two columns store the same thing: one type, unit and scale (and one
    /// span for a rating). Measured ones match on what they measure; a
    /// measured column never matches a free-text one.
    private static func sameField(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        guard let a, let b, JSText.utf8Equal(columnType(a), columnType(b)) else { return false }
        let da = columnDimension(a), db = columnDimension(b)
        if da != nil || db != nil { return da == db }
        guard sameUnitAndScale(a, b) else { return false }
        return columnType(a) != "rating" || RatingSpan(a["rating"]) == RatingSpan(b["rating"])
    }

    /// `list.find((x) => x?.key === key)` over a record's columns or totals.
    private static func find(_ list: JSONValue?, _ key: JSONValue?) -> JSONObject? {
        list?.arrayValue?.first { !Units.isNullish($0) && Units.jsSame($0.objectValue?["key"], key) }?.objectValue
    }

    private static func expression(_ rollup: JSONObject) -> String {
        JSText.removeAllWhitespace(Analytics.truthyString(rollup["expr"]) ?? "")
    }

    /// What the challenge's goal is bound to, as its template defines it, read
    /// once for every tracker asked about.
    private struct Bound {
        var isField: Bool
        var key: JSONValue?
        var template: JSONObject
        /// The template's own column or total; nil when it defines none (an
        /// older challenge), and then only the key can be checked.
        var theirs: JSONObject?
        /// The columns the template's total reads.
        var inputs: [String] = []

        init?(_ goal: Goal?, template: JSONObject) {
            guard let g = goal?.raw, jsTruthy(g["key"]) else { return nil }
            isField = Units.isString(g["basis"], "field")
            guard isField || Units.isString(g["basis"], "rollup") else { return nil }
            key = g["key"]
            self.template = template
            theirs = Challenge.find(template[isField ? "fields" : "rollups"], key)
            if !isField, let theirs {
                let keys = (template["fields"]?.arrayValue ?? []).compactMap { $0.objectValue?["key"]?.stringValue }
                inputs = Rollup.vars(DatasetSchema.rollupAsts([RollupDef(raw: theirs)], fieldKeys: keys).first?.ast)
            }
        }

        /// Does a form carry it, meaning the same thing: a column by type,
        /// unit and scale; a total by its expression and every column it reads?
        func carried(by v: JSONObject) -> Bool {
            guard let mine = Challenge.find(v[isField ? "fields" : "rollups"], key) else { return false }
            guard let theirs else { return true }
            if isField { return Challenge.sameField(mine, theirs) }
            guard JSText.utf8Equal(Challenge.expression(mine), Challenge.expression(theirs)) else { return false }
            return inputs.allSatisfy {
                Challenge.sameField(Challenge.find(v["fields"], .string($0)), Challenge.find(template["fields"], .string($0)))
            }
        }
    }

    /// `compatibleTrackers(challenge, trackers, spaceOf)`: your trackers that
    /// can count for `challenge` as they are, in the order given. One
    /// qualifies when it isn't archived; has the challenge's substrate; is a
    /// workout of the template's sport when the template is a workout's; takes
    /// the same kind of input (`inputFamilies`; a rating over the same span);
    /// writes the same unit at the same scale, or measures the same thing;
    /// adds up the same way when both goals are reaches; carries the column or
    /// total the goal is bound to; lives in the challenge's repo, public when
    /// that is no space; and keeps public what the goal reads.
    ///
    /// `spaceOf` takes a record's `space` and `uri`; the default is the
    /// store's rule, `RepoRecord.spaceURI`.
    public static func compatibleTrackers(_ challenge: ChallengeRef?, trackers: [TrackerRef],
                                          spaceOf: ((String?, String?) -> String?)? = nil) -> [TrackerRef] {
        guard let challenge, let substrate = challenge.value["substrate"]?.stringValue, !substrate.isEmpty else { return [] }
        func space(_ r: RepoRecord) -> String? {
            let found = spaceOf.map { $0(r.space, r.uri) } ?? r.spaceURI
            return found?.isEmpty == true ? nil : found
        }
        let v = challenge.challenge, tpl = template(v), goal = v.goal
        let want = goalAggregationText(goal, substrate: substrate)
        let here = space(challenge)
        let bound = Bound(goal, template: tpl)
        let tplInput = inputFamily(tpl["inputMethod"], substrate)
        let tplDimension = Figures.measureFor(FigureHolder(jsObject: tpl))?.dimension
        let tplWorkout = WorkoutSubject(jsObject: tpl)
        let wantsWorkout = substrate == "dataset" && Workout.isWorkout(tplWorkout)
        let tplSport = wantsWorkout ? Workout.storedSportOf(tplWorkout) : nil
        return trackers.filter { t in
            let tv = t.value
            guard !jsTruthy(tv["archivedAt"]), t.substrate?.rawValue == substrate else { return false }
            if wantsWorkout {
                guard Workout.isWorkout(t) else { return false }
                if let tplSport, Workout.storedSportOf(t).map({ JSText.utf8Equal($0, tplSport) }) != true { return false }
            }
            if substrate != "project" {
                let input = inputFamily(tv["inputMethod"], substrate)
                guard input == tplInput else { return false }
                if input == "rating", RatingSpan(tv["rating"]) != RatingSpan(tpl["rating"]) { return false }
            }
            let dimension = Figures.measureFor(FigureHolder(t))?.dimension
            if tplDimension != nil || dimension != nil {
                guard tplDimension == dimension else { return false }
            } else {
                guard sameUnitAndScale(tv, tpl) else { return false }
            }
            if let want, let have = goalAggregationText(t.goal, substrate: substrate), want != have { return false }
            if let bound, !bound.carried(by: tv) { return false }
            let there = space(t)
            guard there == here else { return false }
            if here == nil, !Units.isString(tv["visibility"], "public") { return false }
            return FieldPrivacy.challengeCountProblem(t, goal: goal) == nil
        }
    }
}
