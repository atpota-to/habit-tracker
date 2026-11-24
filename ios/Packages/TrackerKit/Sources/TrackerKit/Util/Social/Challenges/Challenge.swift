import Foundation

// utils/challenge.js (06 §2.23, §3.6): the goal-driven challenge. A
// challenge's value carries a `substrate`, an optional `goal` (the shared
// `#goal`) and a `template`, the part of a tracker a joiner's copy is cloned
// from (the display `unit` among it).
//
// Two lifecycles exist and both are used (06 fact 5). This file's compares
// instants: the stored datetimes as written, a date alone being midnight UTC
// (fact 4). `Groups.phaseOf` compares local day keys against the date part.
// Do not unify them.
//
// The records are read as the JS reads them, from their raw values: a
// `goal.type`, an `inputMethod`, an `aggregation` this app does not know is
// compared as the string it is (with `===`, `jsStrictEquals`), so an unknown
// one matches what it matches on the web. Where this is narrower than the
// JS, on purpose (no record this app or the web writes does it):
// - a `milestones`, `fields` or `rollups` that is no list is an empty one,
//   and a step that is no object is a step not done, where the JS throws or
//   reads it through `Object.prototype`;
// - a tracker's substrate is the one its collection names
//   (`RepoRecord.substrate`), so a record of a substrate this app does not
//   know is no tracker of any challenge's;
// - an input method or a substrate that names a member of
//   `Object.prototype` (`constructor`) is read as an unknown word, where the
//   JS looks it up there;
// - `metric` reads a `unit` as its text, a `rating` only when it is an
//   object and `fields` and `rollups` only when they are lists (06 §3.6's
//   types), where the JS hands each on as it is; its numeric keys are the
//   string keys of the numeric columns, as `Drafts` hands the dataset
//   serializer its own;
// - a bound is read through `JSDate.parse`, which refuses a day its month
//   lacks (`2026-02-30`) where V8 rolls it on (01 §3.6);
// - `goalAggregation` answers nil for an aggregation this app does not know
//   (`compatibleTrackers` still compares it as the JS does).

/// Where a challenge's window puts `now` (challengeLifecycle), compared as
/// instants.
public enum ChallengeLifecycle: String, Sendable, Codable, CaseIterable {
    case upcoming, active, ended

    /// LIFECYCLE_LABEL.
    public var label: String {
        switch self {
        case .upcoming: "Upcoming"
        case .active: "Active"
        case .ended: "Ended"
        }
    }
}

/// The metric a challenge is built around (metricFor). `scale` is 0...6 and
/// not cut to a whole number (`2.5` stays). `fields` and `rollups` are the
/// raw rows: a draft's, through the dataset serializers when given.
public struct ChallengeMetric: Sendable, Hashable {
    public var substrate: String?
    public var inputMethod: String?
    public var scale: Double
    public var unit: String
    public var rating: RatingDef?
    public var fields: [JSONValue]
    public var rollups: [JSONValue]

    public init(substrate: String?, inputMethod: String?, scale: Double, unit: String, rating: RatingDef?,
                fields: [JSONValue], rollups: [JSONValue]) {
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.scale = scale
        self.unit = unit
        self.rating = rating
        self.fields = fields
        self.rollups = rollups
    }
}

/// A challenge started from scratch, as `metric` reads it
/// (`{ substrate, inputMethod, config }`): `config` is the draft's raw
/// config (`scale`, `unit`, `rating`, `fields`, `rollups`).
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

/// One participant to rank (rankParticipants' row): who, and their standing.
public struct ParticipantRow: Sendable, Hashable {
    public var id: String
    public var status: GoalStatus?

    public init(id: String, status: GoalStatus?) {
        self.id = id
        self.status = status
    }
}

public enum Challenge {
    /// TEMPLATE_KEYS: the tracker keys a template carries, in the JS's order.
    public static let templateKeys = ChallengeTemplate.templateKeys

    /// CHALLENGE_SUBSTRATES: what a new challenge may count, every eligible
    /// substrate but a game, which the challenge lexicons cannot name yet.
    public static let substrates: [Substrate] = Substrate.allCases.filter { $0 != .game && $0.isChallengeEligible }

    /// rankDescriptor: how a challenge ranks, in a few words ("Most km",
    /// "Longest streak", "Lowest kg").
    public static func rankDescriptor(_ v: ChallengeValue?) -> String {
        guard let v else { return "Shared" }
        if names(v.raw["substrate"], "project") { return "Most milestones" }
        let goal = v.raw["goal"]?.objectValue
        let unit = jsTruthyText(v.raw["template"]?.objectValue?["unit"]) ?? ""
        guard let type = goal?["type"], jsTruthy(type) else { return "Track together" }
        if names(type, "streak") { return "Longest streak" }
        if names(type, "reach") {
            return names(goal?["direction"], "decrease")
                ? JSText.trim("Lowest \(unit)")
                : JSText.trim("Most \(unit.isEmpty ? "progress" : unit)")
        }
        if names(type, "range") { return "Best adherence" }
        if names(type, "limit") { return JSText.trim("Least \(unit.isEmpty ? "usage" : unit)") }
        return "Ranked by goal"
    }

    /// challengeLifecycle: upcoming before the start, ended after the end,
    /// active otherwise. Instants, as written: a date alone is midnight UTC,
    /// a datetime without an offset is local time in `cal`'s zone (so
    /// `2026-10-18T23:59:59` ends at the last second of that local day), and
    /// a bound that is no date compares false both ways.
    public static func lifecycle(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> ChallengeLifecycle {
        let nowMs = JSTime.ms(now)
        if let start = bound(v?.raw["startDate"]), nowMs < start { return .upcoming }
        if let end = bound(v?.raw["endDate"]), nowMs > end { return .ended }
        return .active

        func bound(_ x: JSONValue?) -> Double? {
            guard jsTruthy(x) else { return nil }
            return jsNewDate(x, cal: cal).map(JSTime.ms)
        }
    }

    /// challengeProgressFor: one participant's standing, from their tracker
    /// and the entries they logged inside the window (the first ten
    /// characters of each bound, both days counted). Nil without a challenge
    /// or a tracker.
    ///
    /// The challenge's goal stands in for the tracker's own, so everyone is
    /// measured against one objective. A project counts its manual steps
    /// done (a linked step's completion is another tracker's, which may not
    /// be in the space at all), as a status of type `project`.
    ///
    /// Pure, so it scores you from the store and everyone else from records
    /// read out of a group space with the same numbers. The engine is the
    /// caller's (04's `GoalEngine`), read at `now`.
    public static func progress(_ v: ChallengeValue?, tracker: TrackerRef?, entries: [EntryRef], now: Date,
                                engine: GoalEngine) -> GoalStatus? {
        guard let v, let tracker else { return nil }
        let start = jsTruthyText(v.raw["startDate"]).map { JSText.utf16Prefix($0, 10) } ?? "0000-00-00"
        let end = jsTruthyText(v.raw["endDate"]).map { JSText.utf16Prefix($0, 10) } ?? "9999-12-31"

        if tracker.substrate == .project {
            let steps = tracker.value["milestones"]?.arrayValue ?? []
            let total = steps.count
            let done = steps.filter { step in
                guard let m = step.objectValue else { return false }
                return jsTruthy(m["done"]) && !jsTruthy(m["trackerUri"])
            }.count
            return GoalStatus(type: "project", met: total > 0 && done >= total,
                              progress: total > 0 ? Double(done) / Double(total) : nil,
                              current: Double(done), target: Double(total), unit: "milestones",
                              label: "\(done) / \(total) milestones", indeterminate: false)
        }

        let within = entries.filter { e in
            guard let d = e.value["date"], !d.isNull else { return false }
            return jsOrder(d, .string(start)).atLeast && jsOrder(d, .string(end)).atMost
        }
        var shim = tracker
        if let goal = v.raw["goal"], let type = goal.objectValue?["type"], jsTruthy(type) {
            shim.value["goal"] = goal
        }
        return engine.deriveGoalStatus(shim, entries: within, now: now)
    }

    /// rankParticipants: most complete first; a row with no progress after
    /// every row with one; ties keep their order.
    public static func rankParticipants<T>(_ rows: [T], progress: (T) -> Double?) -> [T] {
        rows.stableSorted { a, b in
            switch (progress(a), progress(b)) {
            case (nil, _): false
            case (_?, nil): true
            // `bp - ap` below 0; a NaN difference is a tie.
            case let (ap?, bp?): bp - ap < 0
            }
        }
    }

    /// rankParticipants of rows that carry their status.
    public static func rankParticipants(_ rows: [ParticipantRow]) -> [ParticipantRow] {
        rankParticipants(rows) { $0.status?.progress }
    }

    /// templateFromTracker: the template keys a tracker's record holds, as
    /// they are (a stored `null` stays `null`).
    public static func templateFromTracker(_ t: TrackerRef?) -> JSONObject {
        pickTemplate(t?.value ?? [:])
    }

    /// templateFromDraft: the template a create draft makes, serialized by
    /// the one builder a real tracker uses (`Drafts.buildFields`, handed in
    /// so this file stays free of the create flow), so a challenge and a
    /// tracker can never describe one metric two ways. The draft is built
    /// public, with a name of " " when it has none and no description.
    public static func templateFromDraft(_ draft: TrackerDraft, buildFields: (TrackerDraft) -> JSONObject?) -> JSONObject {
        var d = draft
        if d.name.isEmpty { d.name = " " }
        d.description = ""
        d.visibility = .public
        return pickTemplate(buildFields(d) ?? [:])
    }

    /// buildTemplate: the template a new or edited challenge stores. From a
    /// tracker, its template keys and its `icon` (which a clone takes when
    /// the challenge has none); when editing, the challenge's stored template
    /// as it is (the metric is fixed once made); else the draft's, with
    /// `icon` handed to `buildFields` but not kept (it is no template key).
    public static func buildTemplate(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil, draft: TrackerDraft? = nil,
                                     icon: String = "", buildFields: (TrackerDraft) -> JSONObject?) -> JSONObject? {
        if let tracker {
            var template = templateFromTracker(tracker)
            if let glyph = tracker.value["icon"], jsTruthy(glyph) { template["icon"] = glyph }
            return template
        }
        if let challenge { return challenge.value["template"]?.objectValue }
        var d = draft ?? TrackerDraft()
        d.icon = icon
        return templateFromDraft(d, buildFields: buildFields)
    }

    /// metricFor: the metric a challenge is built around, from the first of
    /// `tracker`, `challenge` (its stored template; the substrate is fixed
    /// once made) and `draft` (from scratch). A draft's columns and totals go
    /// through `serializeFields(fields)` and `serializeRollups(rollups,
    /// numericKeys)` when given (the dataset serializers); without them the
    /// draft's rows are used as they are.
    public static func metric(tracker: TrackerRef? = nil, challenge: ChallengeRef? = nil, draft: ChallengeMetricDraft? = nil,
                              serializeFields: (([JSONValue]) -> [JSONValue])? = nil,
                              serializeRollups: (([JSONValue], [String]) -> [JSONValue]?)? = nil) -> ChallengeMetric {
        if let tracker {
            let v = tracker.value
            return ChallengeMetric(substrate: tracker.substrate?.rawValue, inputMethod: jsTruthyText(v["inputMethod"]),
                                   scale: clampScale(v["scale"]), unit: jsTruthyText(v["unit"]) ?? "",
                                   rating: v["rating"]?.objectValue.map(RatingDef.init(raw:)),
                                   fields: v["fields"]?.arrayValue ?? [], rollups: v["rollups"]?.arrayValue ?? [])
        }
        if let challenge {
            let t = challenge.value["template"]?.objectValue ?? [:]
            return ChallengeMetric(substrate: challenge.value["substrate"]?.stringValue, inputMethod: jsTruthyText(t["inputMethod"]),
                                   scale: clampScale(t["scale"]), unit: jsTruthyText(t["unit"]) ?? "",
                                   rating: t["rating"]?.objectValue.map(RatingDef.init(raw:)),
                                   fields: t["fields"]?.arrayValue ?? [], rollups: t["rollups"]?.arrayValue ?? [])
        }
        let d = draft ?? ChallengeMetricDraft()
        let cfg = d.config
        let rows = cfg["fields"]?.arrayValue ?? []
        let fields = serializeFields.map { $0(rows) } ?? rows
        let numericKeys = fields.compactMap { field -> String? in
            guard let type = field.objectValue?["type"]?.stringValue, metricNumericTypes.contains(type) else { return nil }
            return field.objectValue?["key"]?.stringValue
        }
        let totals = cfg["rollups"]?.arrayValue ?? []
        let rollups = serializeRollups.map { $0(totals, numericKeys) ?? [] } ?? totals
        return ChallengeMetric(substrate: d.substrate, inputMethod: d.inputMethod, scale: clampScale(cfg["scale"]),
                               unit: jsTruthyText(cfg["unit"]) ?? "", rating: cfg["rating"]?.objectValue.map(RatingDef.init(raw:)),
                               fields: fields, rollups: rollups)
    }

    /// goalAggregation: how a reach goal combines a tracker's values (`sum`,
    /// `latest`, `mean`), nil for any other goal or none. A list's or a
    /// game's reach, and a reach on the count of rows, always sum.
    public static func goalAggregation(_ goal: Goal?, substrate: String?) -> GoalAggregation? {
        guard let key = aggregationKey(goal.map { .object($0.raw) }, substrate: substrate.map(JSONValue.string))?.stringValue
        else { return nil }
        return GoalAggregation.allCases.first { JSText.utf8Equal($0.rawValue, key) }
    }

    /// compatibleTrackers: your trackers that can count for `challenge` as
    /// they are (D-3), in their order. One qualifies when it is not archived,
    /// has the challenge's substrate, takes the same kind of input as the
    /// template (a counter and a value both write an amount, every list
    /// input one entry; a rating spans the same min to max), writes the same
    /// unit (trimmed, any case) and scale, aggregates the same way when both
    /// goals are reaches, carries the field or rollup a dataset goal is
    /// bound to meaning the same thing, and lives in the challenge's repo: a
    /// public challenge takes public trackers in no space, a group's takes
    /// trackers in that space (the leak rule).
    ///
    /// `spaceOf` is handed a record's `space` and `uri`; by default the
    /// store's rule, `space`, else the space in the URI.
    public static func compatibleTrackers(_ challenge: ChallengeRef?, trackers: [TrackerRef],
                                          spaceOf: ((String?, String?) -> String?)? = nil) -> [TrackerRef] {
        guard let challenge, let substrate = challenge.value["substrate"], jsTruthy(substrate) else { return [] }
        let v = challenge.value
        let tpl = v["template"]?.objectValue ?? [:]
        let goal = v["goal"].flatMap { jsTruthy($0) ? $0 : nil }
        let want = aggregationKey(goal, substrate: substrate)
        let space: (RepoRecord) -> String? = { record in
            let found = spaceOf.map { $0(record.space, record.uri) } ?? defaultSpaceOf(record.space, record.uri)
            return found.flatMap { $0.isEmpty ? nil : $0 }
        }
        let here = space(challenge)
        var bound: JSONObject?
        if let g = goal?.objectValue, names(g["basis"], "field") || names(g["basis"], "rollup"), jsTruthy(g["key"]) { bound = g }
        let tplInput = inputFamily(tpl["inputMethod"], substrate: substrate)
        let isProject = names(substrate, "project")

        return trackers.filter { t in
            let tv = t.value
            if jsTruthy(tv["archivedAt"]) { return false }
            guard let mine = t.substrate, jsStrictEquals(.string(mine.rawValue), substrate) else { return false }
            if !isProject {
                let input = inputFamily(tv["inputMethod"], substrate: substrate)
                if !jsStrictEquals(input, tplInput) { return false }
                if names(input, "rating"), ratingSpan(tv["rating"]) != ratingSpan(tpl["rating"]) { return false }
            }
            if !JSText.utf8Equal(unitKey(tv["unit"]), unitKey(tpl["unit"])) { return false }
            if clampScale(tv["scale"]) != clampScale(tpl["scale"]) { return false }
            let have = aggregationKey(tv["goal"].flatMap { jsTruthy($0) ? $0 : nil }, substrate: substrate)
            if let want, let have, !jsStrictEquals(want, have) { return false }
            if let bound, !carriesBound(tv, tpl, bound) { return false }
            switch (space(t), here) {
            case (nil, nil): break
            case let (there?, here?) where JSText.utf8Equal(there, here): break
            default: return false
            }
            if here == nil, !names(tv["visibility"], "public") { return false }
            return true
        }
    }

    // MARK: - Underneath

    /// The create flow's numeric column types, for a rollup's operands (a
    /// toggle counts as 0 or 1 here).
    private static let metricNumericTypes: Set<String> = ["number", "rating", "duration", "toggle"]

    /// INPUT_FAMILY: input methods that write the same kind of figure.
    private static let inputFamilies: [String: String] = [
        "toggle": "yes-no", "counter": "amount", "value": "amount", "timer": "amount", "rating": "rating",
        "clock": "clock", "note": "entries", "composer": "entries", "choice": "entries", "form": "form",
        "scorecard": "scorecard",
    ]

    /// DEFAULT_INPUT: the input a record without one is read as (a clone of a
    /// challenge's template gets the same in `joinChallengeByClone`).
    private static let defaultInputs: [String: String] = [
        "number": "value", "time": "clock", "list": "note", "dataset": "form", "game": "scorecard",
    ]

    /// JS `x === "word"`.
    private static func names(_ x: JSONValue?, _ word: String) -> Bool {
        jsStrictEquals(x, .string(word))
    }

    /// pickTemplate: the template keys `v` holds, `null` ones included.
    private static func pickTemplate(_ v: JSONObject) -> JSONObject {
        var template: JSONObject = [:]
        for key in templateKeys {
            if let value = v[key] { template[key] = value }
        }
        return template
    }

    /// `Math.max(0, Math.min(6, Number(s) || 0))`, not cut to a whole number.
    private static func clampScale(_ s: JSONValue?) -> Double {
        Swift.max(0, Swift.min(6, jsNumberOrZero(s)))
    }

    /// `String(u || '').trim().toLowerCase()`.
    private static func unitKey(_ u: JSONValue?) -> String {
        JSText.lowercased(JSText.trim(jsTruthyText(u) ?? ""))
    }

    /// `defaultSpaceOf`: `space || spaceOfUri(uri) || null`.
    private static func defaultSpaceOf(_ space: String?, _ uri: String?) -> String? {
        if let space, !space.isEmpty { return space }
        return SpaceURI.spaceOf(uri)
    }

    /// goalAggregation on the raw goal, the aggregation as the record holds
    /// it (the JS compares an unknown one with `===`).
    private static func aggregationKey(_ goal: JSONValue?, substrate: JSONValue?) -> JSONValue? {
        guard let g = goal?.objectValue, names(g["type"], "reach") else { return nil }
        if names(substrate, "list") || names(substrate, "game") || names(g["basis"], "count") { return .string("sum") }
        if let aggregation = g["aggregation"], jsTruthy(aggregation) { return aggregation }
        return .string("latest")
    }

    /// inputFamily: `(m || DEFAULT_INPUT[substrate]) ? INPUT_FAMILY[that] || that : null`.
    private static func inputFamily(_ method: JSONValue?, substrate: JSONValue) -> JSONValue? {
        let m: JSONValue
        if let method, jsTruthy(method) {
            m = method
        } else if let fallback = defaultInputs[jsString(substrate)] {
            m = .string(fallback)
        } else {
            return nil
        }
        // A table is read by `String(key)`: a list `["toggle"]` is `toggle`.
        return inputFamilies[jsString(m)].map(JSONValue.string) ?? m
    }

    /// ratingSpan: `"<min>..<max>"`, 1 and 5 where a bound is no number
    /// (`null` is 0).
    private static func ratingSpan(_ r: JSONValue?) -> String {
        let object = r?.objectValue
        let min = jsNumber(object?["min"])
        let max = jsNumber(object?["max"])
        return "\(jsNumberString(min.isFinite ? min : 1))..\(jsNumberString(max.isFinite ? max : 5))"
    }

    /// sameField: two dataset columns store the same thing: the same type
    /// (`number` when none), unit and scale, and for a rating the same span.
    private static func sameField(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        guard let a, let b else { return false }
        let typeA = jsTruthy(a["type"]) ? a["type"] : .string("number")
        let typeB = jsTruthy(b["type"]) ? b["type"] : .string("number")
        if !jsStrictEquals(typeA, typeB) { return false }
        if !JSText.utf8Equal(unitKey(a["unit"]), unitKey(b["unit"])) { return false }
        if clampScale(a["scale"]) != clampScale(b["scale"]) { return false }
        if names(typeA, "rating"), ratingSpan(a["rating"]) != ratingSpan(b["rating"]) { return false }
        return true
    }

    /// `String(e || '').replace(/\s+/g, '')`.
    private static func exprKey(_ e: JSONValue?) -> String {
        JSText.removeAllWhitespace(jsTruthyText(e) ?? "")
    }

    /// `(list || []).find((x) => x?.key === key)`.
    private static func find(_ list: JSONValue?, key: JSONValue?) -> JSONObject? {
        (list?.arrayValue ?? []).lazy.compactMap(\.objectValue).first { jsStrictEquals($0["key"], key) }
    }

    /// carriesBound: does a dataset tracker carry the field or rollup the
    /// goal is bound to, meaning the same? Where the template defines it, the
    /// tracker's must match: a field by type, unit and scale; a rollup by its
    /// expression and every field it reads. A template that does not define
    /// it (an older challenge) can only be checked for the key.
    private static func carriesBound(_ tv: JSONObject, _ tpl: JSONObject, _ bound: JSONObject) -> Bool {
        let key = bound["key"]
        if names(bound["basis"], "field") {
            guard let mine = find(tv["fields"], key: key) else { return false }
            guard let theirs = find(tpl["fields"], key: key) else { return true }
            return sameField(mine, theirs)
        }
        guard let mine = find(tv["rollups"], key: key) else { return false }
        guard let theirs = find(tpl["rollups"], key: key) else { return true }
        if !JSText.utf8Equal(exprKey(mine["expr"]), exprKey(theirs["expr"])) { return false }
        // `(tpl.fields || []).map((f) => f?.key)`: a key that is no string
        // matches no name in an expression, and "" matches none either.
        let tplKeys = (tpl["fields"]?.arrayValue ?? []).map { $0.objectValue?["key"]?.stringValue ?? "" }
        let ast = DatasetSchema.rollupAsts([RollupDef(raw: theirs)], fieldKeys: tplKeys).first?.ast
        for name in Rollup.vars(ast) where !sameField(find(tv["fields"], key: .string(name)), find(tpl["fields"], key: .string(name))) {
            return false
        }
        return true
    }

    /// JS `new Date(x)` of a record's value: a string as `JSDate.parse` reads
    /// it (in `cal`'s zone where it has no offset), a list through its text,
    /// a number or a boolean as milliseconds (TimeClip), anything else an
    /// Invalid Date (nil).
    static func jsNewDate(_ x: JSONValue?, cal: JSCalendar) -> Date? {
        switch x {
        case .string(let text)?: return JSDate.parse(text, cal: cal)
        case .array?: return JSDate.parse(jsString(x), cal: cal)
        case .int?, .double?, .bool?, .null?:
            let ms = jsNumber(x)
            guard ms.isFinite, abs(ms) <= JSTime.maxMs else { return nil }
            return JSTime.date(ms: ms.rounded(.towardZero) + 0)
        case .object?, nil: return nil
        }
    }
}
