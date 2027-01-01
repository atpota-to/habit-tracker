// Starting a challenge (docs/ios/port/06-utils-social.md §5.13;
// scripts/check-groups.mjs "starting one"). Rows marked Node were printed by
// Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GroupsDraftTests {
    typealias G = Groups
    typealias B = GroupsBench
    static let trackers = FriendsBench.preview.trackers

    static func draft(_ change: (inout ChallengeDraft) -> Void = { _ in }) -> ChallengeDraft {
        var d = G.emptyDraft(now: B.NOW, cal: B.cal)
        change(&d)
        return d
    }

    static func scratch(_ kind: String, unit: String = "", scale: Double = 0, dimension: String? = nil,
                        win: String? = nil, target: String = "", name: String = "x", _ start: String = "2026-11-01",
                        _ end: String = "2026-11-30") -> ChallengeDraft {
        ChallengeDraft(source: .scratch, kind: kind, unit: unit, scale: scale, dimension: dimension, win: win, target: target,
                       name: name, start: start, end: end)
    }

    static func problem(_ d: ChallengeDraft?, step: DraftStep? = nil) -> DraftProblem? {
        G.draftProblem(d, trackers: trackers, now: B.NOW, step: step, cal: B.cal, viewer: B.metric, locale: B.gb)
    }

    static func blocker(_ d: ChallengeDraft?, step: DraftStep? = nil) -> String {
        G.draftBlocker(d, trackers: trackers, now: B.NOW, step: step, cal: B.cal, viewer: B.metric, locale: B.gb)
    }

    static func rule(_ fields: ChallengeFields?) -> String {
        G.ruleLine(fields?.asValue, words: B.words, cal: B.cal, viewer: B.metric)
    }

    static func titles(_ m: DraftMetric?, _ viewer: UnitsViewer = B.metric) -> [String] { G.winOptions(m, viewer: viewer).map(\.title) }

    // MARK: What it can count

    @Test func kinds() {
        #expect(G.scratchKinds.map(\.id) == ["amount", "count", "yesno", "time", "notes"])
        #expect(G.scratchKinds.allSatisfy { $0.sub.utf16.count <= 21 })
        #expect(G.scratchKinds.map(\.icon) == ["amount", "count", "yesNo", "time", "notes"])
        let names = G.sourceTrackers(Self.trackers).compactMap { $0.value["name"]?.stringValue }
        for name in ["Run", "Reading", "Kitchen reno"] { #expect(names.contains(name)) }
        let archived = SocialBench.with(SocialBench.run, ["archivedAt": "2026-10-01"])
        let connected = SocialBench.with(SocialBench.run, ["connection": ["collection": "x"]])
        let game = SocialBench.T("game", "g", "{}")
        // One that fills itself in starts a challenge as it joins one (D-31).
        #expect(G.sourceTrackers([archived, connected, game, SocialBench.shed]).map(\.rkey) == [connected.rkey, "shed"])
        #expect(G.sourceNote(connected) == "Anyone who joins with a new tracker logs it by hand.")
        #expect(G.sourceNote(SocialBench.run) == "" && G.sourceNote(nil) == "")
    }

    @Test func metrics() throws {
        let run = try FriendsBench.preview.tracker("Run")
        let m = G.metricOf(Self.draft { $0.source = .tracker; $0.trackerUri = run.uri }, trackers: Self.trackers)
        #expect(m == DraftMetric(substrate: .number, inputMethod: "value", unit: "km", scale: 1))
        #expect(Self.titles(m) == ["Most km", "Reach a target", "Every day"])
        func ids(_ kind: String) -> [String] { G.winOptions(G.metricOf(Self.scratch(kind), trackers: []), viewer: B.metric).map(\.id) }
        #expect(ids("yesno") == ["daily", "most"])
        let yes = G.metricOf(Self.scratch("yesno"), trackers: [])
        #expect(Self.titles(yes) == ["Every day", "Most days"])
        #expect(Self.titles(G.metricOf(Self.scratch("time"), trackers: [])) == ["Most time", "Reach a target", "Every day"])
        #expect(Self.titles(G.metricOf(Self.scratch("notes"), trackers: [])) == ["Most entries", "Reach a target", "Every day"])
        #expect(Self.titles(DraftMetric(substrate: .project)) == [] && Self.titles(nil) == [])
        #expect(G.winOptions(DraftMetric(substrate: .number, inputMethod: "rating"), viewer: B.metric).map(\.id) == ["average", "daily"])
        #expect(Self.titles(DraftMetric(substrate: .number, inputMethod: "value"))[0] == "Most in total")
        #expect(Self.titles(DraftMetric(substrate: .dataset))[0] == "Most rows")
        #expect([DraftMetric(substrate: .time), DraftMetric(substrate: .dataset), DraftMetric(substrate: .number), nil].map { G.targetKind($0) }
            == [.hours, .count, .amount, .amount])

        #expect(G.metricOf(Self.scratch("amount", unit: " km ", scale: 9), trackers: [])
            == DraftMetric(substrate: .number, inputMethod: "value", unit: "km", scale: 6))
        #expect(G.metricOf(Self.scratch("count", unit: "x", scale: 2), trackers: [])
            == DraftMetric(substrate: .number, inputMethod: "counter", unit: "x"))
        #expect(G.metricOf(Self.scratch("time", unit: "x", scale: 2), trackers: []) == DraftMetric(substrate: .time, inputMethod: "clock"))
        #expect(G.metricOf(Self.scratch("nope"), trackers: []) == nil && G.metricOf(Self.draft(), trackers: []) == nil)
        #expect(G.metricOf(Self.draft { $0.source = .tracker; $0.trackerUri = "gone" }, trackers: Self.trackers) == nil)
        #expect(G.metricOf(nil, trackers: Self.trackers) == nil)
        let mood = try FriendsBench.preview.tracker("Mood")
        #expect(G.metricOf(Self.draft { $0.source = .tracker; $0.trackerUri = mood.uri }, trackers: Self.trackers)?.rating != nil)
    }

    // MARK: How it is won

    @Test func goals() {
        let km = DraftMetric(substrate: .number, inputMethod: "value", unit: "km", scale: 1)
        let time = DraftMetric(substrate: .time, inputMethod: "clock"), list = DraftMetric(substrate: .list, inputMethod: "note")
        func goal(_ win: String?, _ m: DraftMetric?, _ target: String? = nil) -> JSONObject? {
            G.goalForWin(win, m, target: target, viewer: B.metric, locale: B.gb)
        }
        let sum: JSONObject = ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase"]
        func aims(_ goal: JSONObject, _ n: Int) -> JSONObject { goal.merging(["targetValue": .int(n)]) { $1 } }
        #expect(goal("most", km) == sum && goal("reach", km, "100") == aims(sum, 1000))
        #expect(goal("daily", km) == ["type": "streak", "cadence": ["frequency": "daily"]])
        let seconds: JSONObject = ["type": "reach", "aggregation": "sum", "direction": "increase"]
        #expect(goal("reach", time, "10") == aims(seconds, 36000) && goal("reach", time, "1.25") == aims(seconds, 4500))
        #expect(goal("reach", list, "30.7") == aims(["type": "reach", "basis": "count"], 30) && goal("most", list) == ["type": "reach", "basis": "count"])
        #expect(goal("average", km) == ["type": "reach", "basis": "value", "aggregation": "mean", "direction": "increase"])
        #expect(goal("reach", DraftMetric(substrate: .number, inputMethod: "value", scale: 2), "1.005") == aims(sum, 100))
        for none in ["0", "", "nope", "-3", nil] { #expect(goal("reach", km, none) == aims(sum, 0)) }
        #expect(goal(nil, km) == nil && goal("", km) == nil && goal("most", nil) == nil)

        #expect(G.scratchTemplate(km) == ["inputMethod": "value", "unit": "km", "scale": 1] && G.scratchTemplate(time) == ["inputMethod": "clock"])
        #expect(G.scratchTemplate(nil) == [:] && G.scratchTemplate(DraftMetric(substrate: .number, inputMethod: "toggle")) == ["inputMethod": "toggle"])
    }

    // MARK: The draft

    @Test func dates() throws {
        let d = Self.draft()
        #expect(d == ChallengeDraft(start: "2026-10-18", end: "2026-11-16"))
        let feb = G.defaultDates(now: B.cal.make(2026, 1, 15), cal: B.cal)
        #expect(feb == ("2026-02-15", "2026-03-16"))
        #expect(d.dimension == nil && d.where == .public && d.takePart && d.invitees == [] && d.scale == 0)
        #expect(try JSONDecoder().decode(ChallengeDraft.self, from: JSONEncoder().encode(d)) == d)
    }

    /// A count is whole, and nothing is stored as 0, a target of nothing.
    @Test func aTargetHoldsSomething() {
        let whole = "The target is a whole number, 1 or more.", above = "Set a target above 0."
        func said(_ kind: String, _ target: String, unit: String = "", scale: Double = 0, dimension: String? = nil) -> String {
            Self.blocker(Self.scratch(kind, unit: unit, scale: scale, dimension: dimension, win: "reach", target: target), step: .rules)
        }
        for target in ["0.5", "1.5"] { #expect(said("notes", target) == whole) }
        #expect(said("notes", "1") == "" && said("notes", "0") == above && said("notes", "") == above)
        for target in ["0.4", "0.5", "2.5"] { #expect(said("count", target) == whole && said("amount", target) == whole) }
        #expect(said("count", "1000") == "" && said("amount", "0.04", scale: 1) == above && said("amount", "0.4", scale: 1) == "")
        #expect(said("amount", "0.0000001", dimension: "distance") == above && said("amount", "0.5", dimension: "distance") == "")
        #expect(said("time", "0.5") == "" && said("time", "0.0001") == above)
        // A pad set to a language that writes 2,5 has no point to type.
        #expect(said("amount", "2,5", scale: 1) == "" && said("time", "1,5") == "" && said("count", "2,5") == whole)
        #expect(Groups.goalForWin("reach", DraftMetric(substrate: .time), target: "1,5", viewer: B.metric, locale: B.gb)?["targetValue"] == 5400)
    }

    /// Grouped as the viewer's language groups, it is that number.
    @Test func aTargetOfThousands() throws {
        let de = Locale(identifier: "de_DE")
        func stored(_ target: String, _ locale: Locale, _ m: DraftMetric = DraftMetric(substrate: .number, scale: 1)) -> JSONValue? {
            G.goalForWin("reach", m, target: target, viewer: B.metric, locale: locale)?["targetValue"]
        }
        #expect(["1,500", "12,000", "2,5"].map { stored($0, B.gb) } == [15000, 120_000, 25])
        #expect(["1,500", "1.500", "2,5"].map { stored($0, de) } == [15, 15000, 25])
        #expect(stored("1,500", B.gb, DraftMetric(substrate: .list)) == 1500)
        let steps = Self.scratch("count", unit: "steps", win: "reach", target: "1,500")
        #expect(Self.blocker(steps, step: .rules) == "")
        #expect(G.targetProblem(DraftMetric(substrate: .number), "1,500", viewer: B.metric, locale: de) == G.wholeTarget)
        #expect(G.draftRule(steps, words: B.words, cal: B.cal, viewer: B.metric).hasPrefix("Reach 1,500 steps"))
    }

    @Test func theFlow() throws {
        let run = try FriendsBench.preview.tracker("Run")
        var d = Self.draft()
        #expect(Self.blocker(d) == "Pick what it counts." && Self.blocker(nil) == "Pick what it counts.")
        d.source = .tracker
        #expect(Self.problem(d) == DraftProblem(step: .what, field: .tracker, message: "Pick one of your trackers."))
        d.trackerUri = run.uri
        #expect(Self.blocker(d) == "Pick how it’s won.")
        d.win = "reach"
        #expect(Self.blocker(d) == "Set a target above 0.")
        d.target = "100"
        #expect(Self.blocker(d) == "Give it a name.")
        d.name = "  100 km in November  "
        d.start = "2026-11-01"
        d.end = "2026-10-30"
        #expect(Self.blocker(d) == "The end is before the start.")
        d.end = "2026-11-30"
        #expect(Self.blocker(d) == "")

        d.invitees = [Mention(did: "did:plc:mira", handle: "mira.bsky.social"), Mention(did: "did:plc:mira", handle: "")]
        func fields(_ d: ChallengeDraft, _ me: String? = nil) -> ChallengeFields? {
            G.challengeFields(d, trackers: Self.trackers, myDid: me, viewer: B.metric, locale: B.gb)
        }
        let f = try #require(fields(d))
        #expect(f.name == "100 km in November" && f.substrate == .number && f.allowlist == ["did:plc:mira"])
        #expect(f.goal == ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1000])
        #expect(f.template == ["inputMethod": "value", "unit": "km", "scale": 1])
        #expect(G.dayOf(f.startDate) == "2026-11-01" && G.dayOf(f.endDate) == "2026-11-30" && f.icon == "🏃")
        #expect(f.json.keys.sorted() == ["allowlist", "endDate", "goal", "icon", "name", "startDate", "substrate", "template"])
        #expect(fields(d, FriendsBench.ME)?.allowlist == [FriendsBench.ME, "did:plc:mira"])
        #expect(fields(d, "did:plc:mira")?.allowlist == ["did:plc:mira"])
        #expect(Self.rule(f) == "Reach 100 km between 1 and 30 November")
        #expect(G.draftRule(d, trackers: Self.trackers, words: B.words, cal: B.cal, viewer: B.metric) == "Reach 100 km between 1 and 30 November")
        #expect(G.draftRule(Self.draft(), words: B.words, cal: B.cal, viewer: B.metric) == "")

        d.where = .group
        #expect(fields(d, FriendsBench.ME)?.allowlist == nil)
        #expect(Self.blocker(d, step: .who) == "Name the new group, or pick one.")
        d.groupName = "Crew"
        #expect(Self.blocker(d) == "")
        d.start = "2026-09-01"
        d.end = "2026-10-01"
        #expect(Self.blocker(d) == "The end has already passed.")

        d.name = String(repeating: "🏃", count: 120)
        #expect(fields(d)?.name.unicodeScalars.count == G.nameMax)
        d.end = "soon"
        #expect(fields(d)?.json["endDate"] == nil)
    }

    @Test func whichControl() throws {
        let run = try FriendsBench.preview.tracker("Run")
        var d = Self.draft { $0.source = .tracker; $0.trackerUri = run.uri }
        #expect(Self.problem(d, step: .rules) == DraftProblem(step: .rules, field: .win, message: "Pick how it’s won."))
        d.win = "reach"
        #expect(Self.problem(d)?.field == .target)
        d.win = "most"
        #expect(Self.problem(d)?.field == .name)
        d.name = "x"
        d.end = "2026-01-01"
        #expect(Self.problem(d)?.field == .end)
        d.start = ""
        #expect(Self.problem(d) == DraftProblem(step: .rules, field: .start, message: "Pick a start and an end."))
        d.start = "2026-11-01"
        d.end = "2026-11"
        #expect(Self.problem(d) == DraftProblem(step: .rules, field: .end, message: "Pick a start and an end."))
        d.end = "2026-11-30"
        #expect(Self.problem(d) == nil)
        d.where = .group
        #expect(Self.problem(d)?.field == .group)
        d.win = nil
        #expect(Self.problem(d)?.step == .rules && Self.problem(d, step: .what) == nil)
        #expect(Self.problem(Self.scratch("nope"))?.field == .kind)
        // A project has no way to win to pick.
        let reno = try FriendsBench.preview.tracker("Kitchen reno")
        let build = Self.draft { $0.source = .tracker; $0.trackerUri = reno.uri; $0.name = "Reno" }
        #expect(Self.problem(build) == nil)
        #expect(G.challengeFields(build, trackers: Self.trackers, viewer: B.metric, locale: B.gb)?.goal == nil)
    }

    @Test func fromScratch() throws {
        let km = Self.scratch("amount", unit: "km", scale: 1, win: "most", name: "Autumn kilometres", "2026-10-01", "2026-10-31")
        let f = try #require(G.challengeFields(km, viewer: B.metric, locale: B.gb))
        #expect(f.template == ["inputMethod": "value", "unit": "km", "scale": 1] && f.icon == nil && f.allowlist == nil)
        #expect(f.goal == ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase"])
        #expect(Self.rule(f) == "Most km in October")
        let yes = try #require(G.challengeFields(Self.scratch("yesno", unit: "ignored", win: "daily", "2026-10-01", "2026-10-31"), viewer: B.metric, locale: B.gb))
        #expect(yes.template == ["inputMethod": "toggle"] && Self.rule(yes) == "Every day in October")
    }

    // MARK: Taking part, and the leak rule

    @Test func takingPart() throws {
        let run = try FriendsBench.preview.tracker("Run"), mood = try FriendsBench.preview.tracker("Mood")
        let personal = FriendsBench.record("number", "pulse", space: FriendsBench.PERSONAL, ["name": "Resting pulse", "visibility": "unlisted"])
        let crew = FriendsBench.record("number", "crew", space: B.GROUP, ["name": "Crew km", "visibility": "unlisted"])
        let open = Self.draft(), own = Self.draft { $0.where = .group; $0.group = B.GROUP }, unmade = Self.draft { $0.where = .group }
        let other = Self.draft { $0.where = .group; $0.group = "at:space/\(B.ME)/\(B.NS).group/3other" }
        func binds(_ t: TrackerRef?, _ d: ChallengeDraft) -> Bool { G.bindsAsIs(t, d, spaceOf: \.space) }
        func words(_ t: TrackerRef?, _ d: ChallengeDraft) -> TakePart { G.takePartWords(t, d, spaceOf: \.space) }
        let copy = "Take part with a tracker set up for it"
        #expect(binds(run, open) && words(run, open) == TakePart(label: "Take part, counting Run"))
        #expect(!binds(mood, open))
        #expect(words(mood, open) == TakePart(label: copy, description: "Mood is off your profile, so a new public one set up the same way counts for you."))
        #expect(binds(crew, own) && words(crew, own).label == "Take part, counting Crew km" && !binds(crew, unmade) && !binds(crew, open))
        #expect(!binds(personal, open))
        #expect(words(personal, open).description == "Resting pulse is in a private space, so a new one set up the same way counts for you.")
        #expect(words(personal, own).description == "Resting pulse is in a private space, so a new one set up the same way counts for you in the group.")
        #expect(words(run, own).description == "Run isn’t in the group, so a new one set up the same way counts for you there.")
        #expect(!binds(nil, open) && words(nil, open) == TakePart(label: copy))
        // The copy of one that fills itself in doesn't.
        func connected(_ t: TrackerRef) -> TrackerRef { SocialBench.with(t, ["connection": ["collection": "x"]]) }
        #expect(words(connected(run), open) == TakePart(label: "Take part, counting Run"))
        #expect(words(connected(mood), open).description == "Mood is off your profile, so a new public one you log by hand counts for you.")
        #expect(words(connected(run), own).description == "Run isn’t in the group, so a new one you log by hand counts for you there.")
        #expect(words(connected(personal), open).description == "Resting pulse is in a private space, so a new one you log by hand counts for you.")
        #expect(!binds(SocialBench.with(run, [:], without: ["visibility"]), open))

        func leaves(_ t: TrackerRef?, _ d: ChallengeDraft) -> Bool { G.setupLeaves(t, d, spaceOf: \.space) }
        #expect(leaves(personal, open) && leaves(crew, other) && !leaves(crew, own) && !leaves(run, open) && !leaves(nil, open))
        #expect(leaves(personal, own))
    }

    // MARK: Measured (D-24)

    @Test func measured() throws {
        let mine = try B.measuredRun()
        let m = G.metricOf(Self.draft { $0.source = .tracker; $0.trackerUri = mine.uri }, trackers: [mine])
        #expect(m == DraftMetric(substrate: .number, inputMethod: "value", unit: "m", scale: 3, dimension: "distance"))
        let scratch = G.metricOf(Self.scratch("amount", unit: "km", scale: 1, dimension: "distance"), trackers: [])
        #expect(scratch == m)
        #expect(G.metricOf(Self.scratch("count", unit: "glasses", dimension: "volume"), trackers: [])
            == DraftMetric(substrate: .number, inputMethod: "counter", unit: "glasses"))
        #expect(G.metricOf(Self.scratch("amount", unit: "km", scale: 1), trackers: [])?.dimension == nil)
        #expect(Self.titles(m) == ["Most km", "Reach a target", "Every day"] && Self.titles(m, B.imperial)[0] == "Most mi")
        #expect(G.metricTarget(m, viewer: B.metric) == MetricTarget(unit: "km", step: 0.1, decimals: 2))
        #expect(G.metricTarget(m, viewer: B.imperial) == MetricTarget(unit: "mi", step: 0.1, decimals: 2))
        func free(_ unit: String, _ scale: Int) -> MetricTarget {
            G.metricTarget(DraftMetric(substrate: .number, inputMethod: "value", unit: unit, scale: scale), viewer: B.metric)
        }
        #expect(free("km", 1) == MetricTarget(unit: "km", step: 0.1) && free("kg", 3) == MetricTarget(unit: "kg", step: 0.01))
        #expect(free("", 0) == MetricTarget(unit: "", step: 1) && G.metricTarget(nil, viewer: B.metric) == MetricTarget(unit: "", step: 1))
        func measures(_ dimension: String) -> DraftMetric? { G.metricOf(Self.scratch("amount", dimension: dimension), trackers: []) }
        #expect(G.metricTarget(measures("mass"), viewer: B.metric) == MetricTarget(unit: "kg", step: 0.1, decimals: 1))
        #expect(G.metricTarget(measures("temperature"), viewer: B.metric) == MetricTarget(unit: "°C", step: 0.1, decimals: 1))

        func stored(_ m: DraftMetric?, _ target: String, _ viewer: UnitsViewer) -> JSONValue? {
            G.goalForWin("reach", m, target: target, viewer: viewer, locale: B.gb)?["targetValue"]
        }
        #expect(stored(m, "100", B.metric) == 100_000_000 && stored(m, "100", B.imperial) == 160_934_400)
        #expect(stored(measures("mass"), "10", B.imperial) == 45359)
        #expect(G.scratchTemplate(m) == B.baseKm)
        let d = Self.scratch("amount", unit: "km", scale: 1, dimension: "distance", win: "reach", target: "100")
        let f = try #require(G.challengeFields(d, viewer: B.metric, locale: B.gb))
        #expect(f.template == B.baseKm && f.goal?["targetValue"] == 100_000_000 && Self.rule(f) == "Reach 100 km between 1 and 30 November")
    }

    // MARK: Workouts (D-28)

    @Test func workouts() throws {
        func from(_ t: TrackerRef, _ win: String, target: String = "") -> ChallengeDraft {
            ChallengeDraft(source: .tracker, trackerUri: t.uri, win: win, target: target, name: "Runs", start: "2026-11-01", end: "2026-11-30")
        }
        let mine = B.mineRunning
        func fields(_ d: ChallengeDraft, _ t: TrackerRef) throws -> ChallengeFields {
            try #require(G.challengeFields(d, trackers: [t], myDid: "did:plc:me", viewer: B.metric, locale: B.gb))
        }
        let f = try fields(from(mine, "most"), mine)
        #expect(f.substrate == .dataset && f.icon == "🏃")
        #expect(f.template == ["inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": SocialBench.columns("run")])
        let form = FriendsBench.record("dataset", "form", ["name": "F", "inputMethod": "form", "visibility": "public", "fields": [
            ["key": "reps", "label": "Reps", "type": "number"],
        ]])
        #expect(try fields(from(form, "most"), form).template.keys.sorted() == ["fields", "inputMethod"])
        var invited = from(mine, "most")
        invited.invitees = [Mention(did: "did:plc:mira", handle: "")]
        let goals: [(String, String, JSONObject)] = [
            ("most", "", ["type": "reach", "basis": "count"]), ("reach", "12", ["type": "reach", "basis": "count", "targetValue": 12]),
            ("daily", "", ["type": "streak", "cadence": ["frequency": "daily"]]),
        ]
        for (win, target, goal) in goals {
            invited.win = win
            invited.target = target
            let f = try fields(invited, mine)
            #expect(f.goal == goal)
            #expect(f.json.keys.sorted() == ["allowlist", "endDate", "goal", "icon", "name", "startDate", "substrate", "template"])
        }

        func metric(_ t: TrackerRef) -> DraftMetric? { G.metricOf(from(t, "most"), trackers: [t]) }
        #expect(metric(mine) == DraftMetric(substrate: .dataset, inputMethod: "form", entryMode: "workout", sport: "run"))
        #expect(Self.titles(metric(mine)) == ["Most runs", "Reach a target", "Every day"])
        #expect(Self.titles(metric(B.workout("s", "swim")))[0] == "Most swims")
        #expect(Self.titles(DraftMetric(substrate: .dataset, inputMethod: "form", entryMode: "workout", sport: "ride"))[0] == "Most rides")
        let bare = SocialBench.with(mine, [:], without: ["sport"])
        #expect(metric(bare)?.entryMode == "workout" && metric(bare)?.sport == nil && Self.titles(metric(bare))[0] == "Most workouts")
        for plain in [form, SocialBench.with(form, ["entryMode": "generic", "sport": "run"])] {
            #expect(metric(plain) == DraftMetric(substrate: .dataset, inputMethod: "form") && Self.titles(metric(plain))[0] == "Most rows")
        }
        #expect(G.draftRule(from(mine, "most"), trackers: [mine], words: B.words, cal: B.cal, viewer: B.metric) == "Most runs in November")
    }
}
