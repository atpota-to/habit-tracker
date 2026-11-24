import Foundation
import Testing
import TrackerKit

/// 06 §5.15's model (`Util/Social/Challenges/Challenge.swift`):
/// check-social-models' challenge groups at NOW_SOCIAL and check-groups'
/// window case, then every row of `js-challenges-model.json`,
/// `js-challenges-compatible.json` and the lifecycle of
/// `js-challenges-new-york.json`.
@Suite struct ChallengeTests {
    private typealias X = JSChallengesFixture
    private typealias F = JSAnalyticsFixture

    private static let cal = X.london
    /// NOW_SOCIAL: Sunday 18 October 2026, 20:12 London.
    private static let now = cal.make(2026, 9, 18, 20, 12)
    private static let ns = "to.atpota.tracker"
    private static let did = "did:plc:alex"
    private static let mira = "did:plc:mira"
    private static let group = "at://did:plc:alex/space/to.atpota.tracker.group/3kgroup"
    private static let personal = "at://did:plc:alex/space/to.atpota.tracker.personal/self"

    // MARK: - Records of the social fixture (06 §5.0)

    private static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        let collection = substrate.collection.nsid
        let uri = space.map { "\($0)/\(did)/\(collection)/\(rkey)" } ?? "at://\(did)/\(collection)/\(rkey)"
        var v: JSONObject = ["$type": .string(collection), "visibility": "public", "createdAt": "2026-09-01T08:00:00.000Z"]
        v.merge(value) { $1 }
        return RepoRecord(uri: uri, rkey: rkey, collection: collection, space: space, value: v)
    }

    private static func challenge(_ value: JSONObject, uri: String = "at://did:plc:mira/to.atpota.tracker.challenge/c1", space: String? = nil) -> ChallengeRef {
        var v: JSONObject = ["name": "Autumn kilometres", "startDate": "2026-10-01", "endDate": "2026-10-31", "visibility": "public"]
        v.merge(value) { $1 }
        return RepoRecord(uri: uri, rkey: String(uri.split(separator: "/").last ?? ""), collection: TrackerCollection.challenge.nsid,
                          space: space, value: v)
    }

    private static let run = tracker(.number, "run", [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
        "goal": ["type": "reach", "aggregation": "sum", "targetValue": 2000, "period": "week"],
    ])
    private static let water = tracker(.number, "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0, "color": "slate"])
    private static let stretch = tracker(.number, "stretch", ["name": "Stretch", "inputMethod": "toggle", "scale": 0])
    private static let mood = tracker(.number, "mood", ["name": "Mood", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5], "visibility": "unlisted"])
    private static let read = tracker(.time, "read", ["name": "Reading", "inputMethod": "clock", "categories": ["Papers", "Novel"], "color": "plum"])
    private static let garden = tracker(.list, "garden", ["name": "Garden log", "inputMethod": "note"])
    private static let lifts = tracker(.dataset, "lifts", [
        "name": "Lifts", "inputMethod": "form",
        "fields": [["key": "exercise", "label": "Exercise", "type": "text"], ["key": "reps", "label": "Reps", "type": "number", "scale": 0]],
        "rollups": [["key": "volume", "label": "Volume", "expr": "reps * 2"]],
    ])
    private static let shed = tracker(.project, "shed", ["name": "Shed", "milestones": [["id": "m1", "title": "Pour the base", "done": true, "order": 0], ["id": "m2", "title": "Walls", "order": 1]]])
    private static let secret = tracker(.number, "secret", ["name": "Secret", "inputMethod": "value", "unit": "mg", "scale": 0], space: personal)
    private static let trackers = [run, water, stretch, mood, read, garden, lifts, shed, secret]

    private static func with(_ t: TrackerRef, _ change: (inout JSONObject) -> Void) -> TrackerRef {
        var copy = t
        change(&copy.value)
        return copy
    }

    private static func rkeys(_ list: [TrackerRef]) -> [String] { list.map(\.rkey) }

    // MARK: - 06 §5.15

    @Test func theLifecycleComparesInstants() {
        let lc = { (raw: JSONObject, now: Date, cal: JSCalendar) in Challenge.lifecycle(ChallengeValue(raw: raw), now: now, cal: cal) }
        #expect(lc(["startDate": "2026-10-19"], Self.now, Self.cal) == .upcoming)
        #expect(lc(["endDate": "2026-10-18"], Self.now, Self.cal) == .ended, "a date alone ends at midnight UTC")
        #expect(lc(["endDate": "2026-10-18T23:59:59"], Self.now, Self.cal) == .active)
        #expect(lc(["startDate": "2026-10-18"], Self.now, Self.cal) == .active)
        #expect(lc([:], Self.now, Self.cal) == .active)
        #expect(Challenge.lifecycle(nil, now: Self.now, cal: Self.cal) == .active)
        let ny = X.newYork
        #expect(lc(["endDate": "2026-10-18"], ny.make(2026, 9, 18, 10, 0), ny) == .ended)
        #expect(lc(["endDate": "2026-10-18"], ny.make(2026, 9, 17, 19, 0), ny) == .active)
        #expect(ChallengeLifecycle.allCases.map(\.label) == ["Upcoming", "Active", "Ended"])
    }

    @Test func theTemplateKeysAndTheSubstrates() {
        #expect(Challenge.templateKeys == ["inputMethod", "unit", "scale", "rating", "vocabulary", "categories", "fields", "rollups", "milestones"])
        #expect(Challenge.substrates == [.number, .time, .list, .dataset, .project])
    }

    @Test func templatesFromATracker() {
        #expect(Challenge.templateFromTracker(Self.run) == ["inputMethod": "value", "unit": "km", "scale": 1])
        #expect(Challenge.templateFromTracker(Self.lifts) == ["inputMethod": "form", "fields": Self.lifts.value["fields"], "rollups": Self.lifts.value["rollups"]])
        #expect(Challenge.templateFromTracker(nil) == [:])
        let nulls = Self.tracker(.number, "n", ["unit": .null, "inputMethod": "value", "name": "x"])
        #expect(Challenge.templateFromTracker(nulls) == ["inputMethod": "value", "unit": .null], "a stored null stays null")
    }

    @Test func templatesFromADraft() {
        let draft = TrackerDraft(substrate: .number)
        let fromDraft = Challenge.templateFromDraft(draft) { d in
            ["substrate": .string(d.substrate?.rawValue ?? ""), "name": .string(d.name), "unit": "km", "scale": 2, "junk": 1]
        }
        #expect(fromDraft == ["unit": "km", "scale": 2], "the template keys of what buildFields returns")

        let glyph = Self.with(Self.run) { $0["icon"] = "🏃" }
        let none: (TrackerDraft) -> JSONObject? = { _ in nil }
        #expect(Challenge.buildTemplate(tracker: glyph, buildFields: none) == ["icon": "🏃", "inputMethod": "value", "unit": "km", "scale": 1])
        #expect(Challenge.buildTemplate(tracker: Self.run, buildFields: none) == ["inputMethod": "value", "unit": "km", "scale": 1], "no icon, no icon key")
        let stored = Self.challenge(["template": ["inputMethod": "clock"]])
        #expect(Challenge.buildTemplate(challenge: stored, buildFields: none) == ["inputMethod": "clock"], "editing keeps the stored template")

        var seen: [TrackerDraft] = []
        let built = Challenge.buildTemplate(draft: TrackerDraft(substrate: .number, inputMethod: .value), icon: "🏃") { d in
            seen.append(d)
            return ["inputMethod": .string(d.inputMethod?.rawValue ?? ""), "icon": .string(d.icon), "unit": "km"]
        }
        #expect(built == ["inputMethod": "value", "unit": "km"])
        #expect(seen.first?.icon == "🏃", "the icon reaches buildFields but not the template")
        #expect(seen.first?.name == " " && seen.first?.visibility == .public && seen.first?.description == "")
    }

    @Test func theMetric() {
        let m = Challenge.metric(tracker: Self.with(Self.run) { $0["scale"] = 9 })
        #expect(m == ChallengeMetric(substrate: "number", inputMethod: "value", scale: 6, unit: "km", rating: nil, fields: [], rollups: []))
        let c = Self.challenge(["substrate": "time", "template": ["inputMethod": "clock", "scale": -3]])
        #expect(Challenge.metric(challenge: c) == ChallengeMetric(substrate: "time", inputMethod: "clock", scale: 0, unit: "", rating: nil, fields: [], rollups: []))
        #expect(Challenge.metric(tracker: Self.run, challenge: c).substrate == "number", "a tracker wins over a challenge")

        let fields: [JSONValue] = [["label": "Reps", "type": "number"]]
        let rollups: [JSONValue] = [["label": "X", "expr": "reps"]]
        let draft = ChallengeMetricDraft(substrate: "dataset", inputMethod: "form",
                                         config: ["scale": "3", "unit": "kg", "fields": .array(fields), "rollups": .array(rollups)])
        let raw = Challenge.metric(draft: draft)
        #expect(raw.scale == 3 && raw.unit == "kg" && raw.fields == fields && raw.rollups == rollups, "a draft without serializers keeps its rows")
        var seenKeys: [[String]] = []
        let ser = Challenge.metric(draft: draft, serializeFields: { $0.map { x in .object(["key": "reps"].merging(x.objectValue ?? [:]) { $1 }) } },
                                   serializeRollups: { _, keys in seenKeys.append(keys); return nil })
        #expect(seenKeys == [["reps"]], "rollups see the numeric keys")
        #expect(ser.rollups == [], "and none is an empty list")
        #expect(Challenge.metric() == ChallengeMetric(substrate: nil, inputMethod: nil, scale: 0, unit: "", rating: nil, fields: [], rollups: []))
    }

    @Test func goalAggregations() {
        let goal = { (raw: JSONObject) in Goal(raw: raw) }
        #expect(Challenge.goalAggregation(goal(["type": "reach"]), substrate: "number") == .latest)
        #expect(Challenge.goalAggregation(goal(["type": "reach", "aggregation": "mean"]), substrate: "time") == .mean)
        #expect(Challenge.goalAggregation(goal(["type": "reach", "aggregation": "mean"]), substrate: "game") == .sum)
        #expect(Challenge.goalAggregation(goal(["type": "limit"]), substrate: "number") == nil)
        #expect(Challenge.goalAggregation(nil, substrate: "number") == nil)
    }

    @Test func rankDescriptors() {
        let rank = { (raw: JSONObject) in Challenge.rankDescriptor(ChallengeValue(raw: raw)) }
        #expect(rank(["substrate": "number", "goal": ["type": "reach", "aggregation": "sum"], "template": ["unit": "km"]]) == "Most km")
        #expect(Challenge.rankDescriptor(nil) == "Shared")
        #expect(rank(["substrate": "project"]) == "Most milestones")
        #expect(rank([:]) == "Track together")
        #expect(rank(["goal": ["type": "streak"]]) == "Longest streak")
        #expect(rank(["goal": ["type": "reach"]]) == "Most progress")
        #expect(rank(["goal": ["type": "reach"], "template": ["unit": "km"]]) == "Most km")
        #expect(rank(["goal": ["type": "reach", "direction": "decrease"], "template": ["unit": "kg"]]) == "Lowest kg")
        #expect(rank(["goal": ["type": "reach", "direction": "decrease"]]) == "Lowest")
        #expect(rank(["goal": ["type": "range"]]) == "Best adherence")
        #expect(rank(["goal": ["type": "limit"]]) == "Least usage")
        #expect(rank(["goal": ["type": "limit"], "template": ["unit": "cups"]]) == "Least cups")
        #expect(rank(["goal": ["type": "other"]]) == "Ranked by goal")
    }

    @Test func rankingParticipants() {
        let rows = [ParticipantRow(id: "1", status: GoalStatus(progress: nil)), ParticipantRow(id: "2", status: GoalStatus(progress: 0.5)),
                    ParticipantRow(id: "3", status: GoalStatus(progress: 1)), ParticipantRow(id: "4", status: nil),
                    ParticipantRow(id: "5", status: GoalStatus(progress: 0))]
        #expect(Challenge.rankParticipants(rows).map(\.id) == ["3", "2", "5", "1", "4"])
    }

    @Test func compatibleTrackers() {
        let km = Self.challenge(["substrate": "number", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 4000],
                                 "template": ["inputMethod": "value", "unit": "km", "scale": 1]])
        #expect(Self.rkeys(Challenge.compatibleTrackers(km, trackers: Self.trackers)) == ["run"])
        let variants: [(String, TrackerRef, Bool)] = [
            ("archived", Self.with(Self.run) { $0["archivedAt"] = "2026-10-01T00:00:00Z" }, false),
            ("unlisted", Self.with(Self.run) { $0["visibility"] = "unlisted" }, false),
            ("no visibility", Self.with(Self.run) { $0["visibility"] = nil }, false),
            ("other unit", Self.with(Self.run) { $0["unit"] = "mi" }, false),
            ("unit case and spaces", Self.with(Self.run) { $0["unit"] = " KM " }, true),
            ("other scale", Self.with(Self.run) { $0["scale"] = 2 }, false),
            ("latest goal", Self.with(Self.run) { $0["goal"] = ["type": "reach", "aggregation": "latest", "targetValue": 50] }, false),
            ("default (latest) goal", Self.with(Self.run) { $0["goal"] = ["type": "reach", "targetValue": 50] }, false),
            ("streak goal", Self.with(Self.run) { $0["goal"] = ["type": "streak", "cadence": ["frequency": "daily"]] }, true),
            ("no goal", Self.with(Self.run) { $0["goal"] = nil }, true),
            ("in a space", Self.tracker(.number, "run2", Self.run.value, space: Self.personal), false),
            ("someone else’s substrate", Self.tracker(.time, "clock", ["unit": "km", "scale": 1]), false),
        ]
        for (what, t, fits) in variants {
            #expect(Challenge.compatibleTrackers(km, trackers: [t]).count == (fits ? 1 : 0), "\(what)")
        }
        let streak = Self.challenge(["substrate": "number", "goal": ["type": "streak"], "template": ["inputMethod": "toggle", "scale": 0]])
        #expect(Self.rkeys(Challenge.compatibleTrackers(streak, trackers: Self.trackers)) == ["stretch"])
        let list = Self.challenge(["substrate": "list", "goal": ["type": "reach", "targetValue": 30], "template": ["inputMethod": "note"]])
        #expect(Self.rkeys(Challenge.compatibleTrackers(list, trackers: Self.trackers)) == ["garden"])
        let ownMean = Self.with(Self.garden) { $0["goal"] = ["type": "reach", "aggregation": "mean", "targetValue": 2] }
        #expect(Challenge.compatibleTrackers(list, trackers: [ownMean]).count == 1, "a list goal always sums")
        let vol = Self.challenge(["substrate": "dataset", "goal": ["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum"],
                                  "template": ["inputMethod": "form"]])
        #expect(Challenge.compatibleTrackers(vol, trackers: [Self.lifts]).count == 1)
        let tonnage = Self.challenge(["substrate": "dataset", "goal": ["type": "reach", "basis": "rollup", "key": "tonnage", "aggregation": "sum"],
                                      "template": ["inputMethod": "form"]])
        #expect(Challenge.compatibleTrackers(tonnage, trackers: [Self.lifts]).isEmpty)

        let inGroup = Self.challenge(["substrate": "number", "visibility": "unlisted", "goal": ["type": "reach", "aggregation": "sum"],
                                      "template": ["unit": "km", "scale": 1]],
                                     uri: "\(Self.group)/\(Self.mira)/\(Self.ns).challenge/c2", space: Self.group)
        var groupValue = Self.run.value
        groupValue["visibility"] = "unlisted"
        let groupRun = Self.tracker(.number, "grun", groupValue, space: Self.group)
        let personalRun = Self.tracker(.number, "prun", Self.run.value, space: Self.personal)
        #expect(Self.rkeys(Challenge.compatibleTrackers(inGroup, trackers: [Self.run, groupRun, personalRun])) == ["grun"])
        #expect(Challenge.compatibleTrackers(inGroup, trackers: [Self.run, groupRun], spaceOf: { space, _ in space }).count == 1)
        #expect(Challenge.compatibleTrackers(nil, trackers: Self.trackers).isEmpty)
        #expect(Challenge.compatibleTrackers(RepoRecord(uri: "at://did:plc:mira/to.atpota.tracker.challenge/c0", rkey: "c0",
                                                        collection: TrackerCollection.challenge.nsid, value: [:]),
                                             trackers: Self.trackers).isEmpty)
    }

    @Test func theFirstAndTheLastDayCount() throws {
        // check-groups: windows with the same date part, so the last day counts.
        let v = ChallengeValue(raw: ["startDate": "2026-10-01T12:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z",
                                     "goal": ["type": "reach", "aggregation": "sum"]])
        let t = RepoRecord(uri: "at://x/to.atpota.tracker.number/t", rkey: "t", collection: TrackerCollection.number.nsid,
                           value: ["inputMethod": "value", "scale": 0])
        let entries = [("2026-09-30", 5), ("2026-10-01", 1), ("2026-10-31", 2)].enumerated().map { i, e in
            RepoRecord(uri: "at://x/to.atpota.tracker.entry/e\(i)", rkey: "e\(i)", collection: TrackerCollection.entry.nsid,
                       value: ["date": .string(e.0), "value": .int(e.1)])
        }
        let status = try #require(Challenge.progress(v, tracker: t, entries: entries, now: Self.now, engine: GoalEngine(cal: Self.cal)))
        #expect(status.current == 3, "the day before does not count")
        #expect(Challenge.progress(nil, tracker: t, entries: entries, now: Self.now, engine: GoalEngine(cal: Self.cal)) == nil)
        #expect(Challenge.progress(v, tracker: nil, entries: entries, now: Self.now, engine: GoalEngine(cal: Self.cal)) == nil)
        let project = try #require(Challenge.progress(ChallengeValue(raw: [:]), tracker: Self.shed, entries: [], now: Self.now,
                                                     engine: GoalEngine(cal: Self.cal)))
        #expect(project == GoalStatus(type: "project", met: false, progress: 0.5, current: 1, target: 2, unit: "milestones",
                                      label: "1 / 2 milestones", indeterminate: false))
    }

    // MARK: - js-challenges-model.json

    @Test func everyModelRowAsTheJSAnswers() throws {
        let fixture = try X.load("js-challenges-model")
        var rows = Mismatches()

        let labels = try F.object(fixture["labels"])
        rows.check(labels.count, ChallengeLifecycle.allCases.count, "LIFECYCLE_LABEL's size")
        for lifecycle in ChallengeLifecycle.allCases {
            rows.checkText(lifecycle.label, labels[lifecycle.rawValue]?.stringValue, "LIFECYCLE_LABEL.\(lifecycle)")
        }
        rows.checkLines(Challenge.templateKeys, try F.list(fixture["keys"]).map { try F.string($0) }, "TEMPLATE_KEYS")
        rows.checkLines(Challenge.substrates.map(\.rawValue), try F.list(fixture["substrates"]).map { try F.string($0) }, "CHALLENGE_SUBSTRATES")

        for row in try F.rows(fixture["rank"]) {
            rows.checkText(Challenge.rankDescriptor(X.challengeValue(row["v"])), try F.string(row["r"]), "rankDescriptor \(row)")
        }
        try Self.checkLifecycles(fixture, cal: Self.cal, &rows)

        // challengeProgressFor.
        let now = try X.instant(fixture["now"])
        let engine = GoalEngine(cal: Self.cal)
        let trackers = try F.list(fixture["trackers"]).map { try X.record($0) }
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(fixture["entriesByTracker"]) {
            entries[uri] = try F.list(list).map { try X.record($0, collection: TrackerCollection.entry.nsid) }
        }
        let challenges = try F.list(fixture["challenges"]).map(X.challengeValue)
        for cells in try F.lists(fixture["progress"]) {
            let (c, t) = (try F.int(cells[0]), try F.int(cells[1]))
            let got = Challenge.progress(challenges[c], tracker: trackers[t], entries: entries[trackers[t].uri] ?? [], now: now, engine: engine)
            let want = try cells[2].arrayValue.map { try JSGoalsFixture.line($0[...]) }
            rows.checkText(got.map(JSGoalsFixture.line), want, "progress challenge \(c) tracker \(trackers[t].rkey)")
        }
        let groups = try F.object(fixture["groups"])
        let groupsStatus = Challenge.progress(X.challengeValue(groups["v"]), tracker: try X.record(groups["t"]),
                                              entries: try F.list(groups["entries"]).map { try X.record($0, collection: TrackerCollection.entry.nsid) },
                                              now: now, engine: engine)
        rows.checkText(groupsStatus.map(JSGoalsFixture.line), try JSGoalsFixture.line(try F.list(groups["r"])[...]), "check-groups' window")

        // templateFromTracker and buildTemplate of a tracker.
        for row in try F.rows(fixture["templates"]) {
            let t = try X.optionalRecord(row["t"])
            rows.checkText(X.written(.object(Challenge.templateFromTracker(t))), X.written(row["r"]), "templateFromTracker \(t?.rkey ?? "null")")
            if let t, let built = row["built"] {
                rows.checkText(X.written(Challenge.buildTemplate(tracker: t, buildFields: { _ in nil }).map(JSONValue.object)), X.written(built),
                               "buildTemplate \(t.rkey)")
            }
        }

        // templateFromDraft and buildTemplate of a draft, through Drafts.buildFields.
        let t0 = try X.instant(fixture["t0"])
        let buildFields: (TrackerDraft) -> JSONObject? = { Drafts.buildFields($0, now: t0, cal: Self.cal, newId: JSDraftsFixture.newId) }
        for (i, row) in try F.rows(fixture["drafts"]).enumerated() {
            let d = JSDraftsFixture.draft(row["d"])
            rows.checkText(X.written(.object(Challenge.templateFromDraft(d, buildFields: buildFields))), X.written(row["r"]), "templateFromDraft \(i)")
            rows.checkText(X.written(Challenge.buildTemplate(draft: d, icon: "🏃", buildFields: buildFields).map(JSONValue.object)),
                           X.written(row["built"]), "buildTemplate draft \(i)")
        }

        // metricFor.
        for row in try F.rows(fixture["metrics"]) {
            let tracker = try X.optionalRecord(row["tracker"])
            let challenge = try X.optionalRecord(row["challenge"], collection: TrackerCollection.challenge.nsid)
            let draft = row["draft"]?.objectValue.map {
                ChallengeMetricDraft(substrate: $0["substrate"]?.stringValue, inputMethod: $0["inputMethod"]?.stringValue,
                                     config: $0["config"]?.objectValue ?? [:])
            }
            let keyFields: ([JSONValue]) -> [JSONValue] = { $0.map { x in .object(["key": "reps"].merging(x.objectValue ?? [:]) { $1 }) } }
            let got: ChallengeMetric
            switch row["sers"]?.stringValue {
            case "keyed"?:
                got = Challenge.metric(tracker: tracker, challenge: challenge, draft: draft, serializeFields: keyFields, serializeRollups: { rs, keys in
                    rs.map { x in
                        var o = x.objectValue ?? [:]
                        o["keys"] = .array(keys.map(JSONValue.string))
                        return .object(o)
                    }
                })
            case "blank"?:
                got = Challenge.metric(tracker: tracker, challenge: challenge, draft: draft, serializeFields: keyFields, serializeRollups: { _, _ in nil })
            default:
                got = Challenge.metric(tracker: tracker, challenge: challenge, draft: draft)
            }
            rows.checkText(Self.metricLine(got), try Self.metricLine(try F.object(row["r"])), "metricFor \(row)")
        }

        // goalAggregation: an aggregation this app does not know reads nil.
        for row in try F.rows(fixture["aggregations"]) {
            let goal = row["g"]?.objectValue.map(Goal.init(raw:))
            let want = row["r"]?.stringValue.flatMap { GoalAggregation(rawValue: $0) }?.rawValue
            rows.checkText(Challenge.goalAggregation(goal, substrate: row["s"]?.stringValue)?.rawValue, want, "goalAggregation \(row)")
        }

        for row in try F.rows(fixture["compatible"]) { try Self.checkCompatible(row, &rows) }

        for row in try F.rows(fixture["ranks"]) {
            let input = try F.lists(row["rows"]).map { cells in (id: try F.int(cells[0]), progress: cells.count > 1 ? try F.num(cells[1]) : nil) }
            let got = Challenge.rankParticipants(input) { $0.progress }.map(\.id)
            rows.check(got, try F.list(row["order"]).map { try F.int($0) }, "rankParticipants \(row)")
        }
        rows.report("js-challenges-model")
        X.note("model", rows)
    }

    @Test func everyDrawnChallengeAsTheJSAnswers() throws {
        let fixture = try X.load("js-challenges-compatible")
        var rows = Mismatches()
        for row in try F.rows(fixture["drawn"]) { try Self.checkCompatible(row, &rows) }
        let pool = try F.list(fixture["pool"]).map { try X.record($0) }
        for row in try F.rows(fixture["overPool"]) {
            let c = try X.optionalRecord(row["c"], collection: TrackerCollection.challenge.nsid)
            rows.check(Self.kept(Challenge.compatibleTrackers(c, trackers: pool), in: pool), try F.list(row["keep"]).map { try F.int($0) },
                       "over the pool: \(c?.uri ?? "null")")
        }
        rows.report("js-challenges-compatible")
        X.note("compatible", rows)
    }

    @Test func theLifecycleInNewYork() throws {
        var rows = Mismatches()
        try Self.checkLifecycles(try X.load("js-challenges-new-york"), cal: X.newYork, &rows)
        rows.report("js-challenges-new-york lifecycle")
    }

    // MARK: - Shared

    private static func checkLifecycles(_ fixture: JSONObject, cal: JSCalendar, _ rows: inout Mismatches) throws {
        let windows = try F.list(fixture["windows"]).map(X.challengeValue)
        let nows = try F.list(fixture["nows"]).map(X.instant)
        for cells in try F.lists(fixture["lifecycle"]) {
            let (w, n) = (try F.int(cells[0]), try F.int(cells[1]))
            rows.checkText(Challenge.lifecycle(windows[w], now: nows[n], cal: cal).rawValue, try F.string(cells[2]),
                           "lifecycle \(fixture["windows"]?.arrayValue?[w] ?? .null) at \(JSCoreFixture.ms(nows[n]))")
        }
    }

    private static func checkCompatible(_ row: JSONObject, _ rows: inout Mismatches) throws {
        let c = try X.optionalRecord(row["c"], collection: TrackerCollection.challenge.nsid)
        let pool = try F.list(row["pool"]).map { try X.record($0) }
        let spaceOf: ((String?, String?) -> String?)? = row["spaceOf"]?.stringValue == "space" ? { space, _ in space } : nil
        let got = kept(Challenge.compatibleTrackers(c, trackers: pool, spaceOf: spaceOf), in: pool)
        rows.check(got, try F.list(row["keep"]).map { try F.int($0) }, "compatibleTrackers \(row["name"]?.stringValue ?? c?.uri ?? "null")")
    }

    /// The places in `pool` of what a filter of it kept, in order.
    private static func kept(_ list: [TrackerRef], in pool: [TrackerRef]) -> [Int] {
        var out: [Int] = []
        var at = 0
        for record in list {
            while at < pool.count, pool[at] != record { at += 1 }
            if at < pool.count { out.append(at) }
            at += 1
        }
        return out
    }

    /// A metric as one line. The JS hands a record's value on as it is; the
    /// port reads it as 06 §3.6 types it, so the JS's answer is read the same
    /// way first: a unit as its text, a rating only when it is an object,
    /// columns and totals only when they are a list.
    private static func metricLine(_ m: ChallengeMetric) -> String {
        [m.substrate ?? "-", m.inputMethod ?? "-", F.text(m.scale), m.unit, X.written(m.rating.map { .object($0.raw) }),
         X.written(.array(m.fields)), X.written(.array(m.rollups))].joined(separator: " | ")
    }

    /// The same of the JS's answer. The keyed serializer echoes the numeric
    /// keys it was handed into each total (`keys`): the port hands only the
    /// string keys on (06 §2.23's build correction), so a key of another kind
    /// is left out of the echo before comparing.
    private static func metricLine(_ o: JSONObject) throws -> String {
        let rollups = (o["rollups"]?.arrayValue ?? []).map { total -> JSONValue in
            guard var row = total.objectValue, let keys = row["keys"]?.arrayValue else { return total }
            row["keys"] = .array(keys.filter { $0.stringValue != nil })
            return .object(row)
        }
        return [o["substrate"]?.stringValue ?? "-", o["inputMethod"]?.stringValue ?? "-", F.text(try F.num(o["scale"])),
                o["unit"].map { $0.stringValue ?? jsString($0) } ?? "", X.written(o["rating"]?.objectValue.map(JSONValue.object)),
                X.written(.array(o["fields"]?.arrayValue ?? [])), X.written(.array(rollups))].joined(separator: " | ")
    }
}
