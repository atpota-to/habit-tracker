import Foundation
import Testing
import TrackerKit

/// 06 §5.13, joining and starting one (check-groups, en-GB, NOW_FRIENDS):
/// `GroupsJoin.swift` and `GroupsDraft.swift`.
extension GroupsTests {
    private typealias G = JSGroupsFixture

    private static var cal: JSCalendar { G.london }
    private static var now: Date { G.nowFriends }
    private static var words: DateWords { G.gb }

    /// Words that hold a date, compared exactly but for what ICU versions
    /// write differently in a date (`JSChallengesFixture.dateWords`).
    private static func same(_ got: String, _ want: String) -> Bool {
        G.dateWords(got) == G.dateWords(want)
    }

    private static func challenge(_ uri: String, _ value: JSONObject) -> ChallengeRef {
        RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.challenge.nsid, value: value)
    }

    // MARK: - Joining (D-3)

    @Test func joiningYourCompatibleTrackerByDefault() throws {
        let p = try G.preview()
        let run = try p.tracker("Run")
        let checkins = p.snapshot.checkins?.checkins.checkins ?? []
        let m = Groups.joinModel(G.november, trackers: p.trackers, checkins: checkins, words: Self.words)
        #expect(m.options.map(\.title) == ["Your Run tracker"])
        #expect(m.defaultValue == run.uri)
        #expect(Self.same(m.options.first?.description ?? "",
                          "What you log in Run from 1 November counts, so you log once. It’s public and uses km, so it qualifies."))
        #expect(m.copyTitle == "A new tracker for this")
        #expect(m.copyDescription == "Starts empty, set up exactly like everyone else’s. Your check-in would ask for it as well as Run.")
        #expect(m.checkin == JoinCheckin(id: "evening", name: "Evening"))
        #expect(Groups.checkinWords(m.checkin) == "Add it to the Evening check-in")
        #expect(Self.same(Groups.joinSentence(G.november, words: Self.words),
                          "Joining is public: your name and November km show on the board. Leave any time; what you log stays yours."))
    }

    @Test func noCompatibleTrackerMeansACopy() throws {
        let p = try G.preview()
        var value = G.novemberValue
        value["template"] = ["inputMethod": "value", "unit": "miles", "scale": 1]
        let m = Groups.joinModel(Self.challenge("at://x/to.atpota.tracker.challenge/kg", value), trackers: p.trackers,
                                 checkins: p.snapshot.checkins?.checkins.checkins ?? [], words: Self.words)
        #expect(m.options.isEmpty)
        #expect(m.defaultValue == "copy")
        #expect(m.copyDescription == "Starts empty, set up exactly like everyone else’s.")
        #expect(m.checkin?.id == "morning", "the first check-in")
    }

    /// The check-in a copy would join, and whether it already asks for a
    /// tracker that counts (answers read off node).
    @Test func theCheckinACopyWouldJoin() {
        let tracker = { (rkey: String, name: String) in
            RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.number/\(rkey)", rkey: rkey, collection: TrackerCollection.number.nsid,
                       value: ["name": .string(name), "inputMethod": "value", "unit": "km", "scale": 1, "visibility": "public"])
        }
        let run = tracker("a", "Run")
        let run2 = tracker("b", "Run 2")
        let c = Self.challenge("at://did:plc:x/to.atpota.tracker.challenge/n",
                               ["substrate": "number", "template": ["inputMethod": "value", "unit": "km", "scale": 1], "goal": ["type": "reach", "aggregation": "sum"]])
        let checkin = { (id: String, name: String, asks: [String]) in
            CheckinDef(raw: ["id": .string(id), "name": .string(name), "trackers": .array(asks.map(JSONValue.string))])
        }
        // Two trackers count, and no check-in asks for either: the first check-in, no "as well as".
        let none = Groups.joinModel(c, trackers: [run, run2], checkins: [checkin("m", "Morning", ["at://other"]), checkin("e", "Evening", [])], words: Self.words)
        #expect(none.options.map(\.title) == ["Your Run tracker", "Your Run 2 tracker"])
        #expect(none.copyDescription == "Starts empty, set up exactly like everyone else’s.")
        #expect(none.checkin == JoinCheckin(id: "m", name: "Morning"))
        // The check-in that asks for one of them, named by the one it asks for.
        let holding = Groups.joinModel(c, trackers: [run, run2], checkins: [checkin("m", "Morning", []), checkin("e", "Evening", [run2.uri])], words: Self.words)
        #expect(holding.copyDescription == "Starts empty, set up exactly like everyone else’s. Your check-in would ask for it as well as Run 2.")
        #expect(holding.checkin == JoinCheckin(id: "e", name: "Evening"))
        // Signed out is on no list, even one that holds an empty DID.
        var value = G.novemberValue
        value["allowlist"] = ["", "did:plc:mira"]
        let listed = Self.challenge("at://did:plc:maker/to.atpota.tracker.challenge/3x", value)
        #expect(Groups.notInvited(listed, viewerDid: ""))
        #expect(Groups.notInvited(listed, viewerDid: nil))
        #expect(!Groups.notInvited(listed, viewerDid: "did:plc:mira"))
    }

    @Test func joiningAGroupNoCheckinTheMembersSeeIt() throws {
        let p = try G.preview()
        let space = "at://\(G.previewDid)/space/to.atpota.tracker.group/3grp"
        let c = Self.challenge("\(space)/\(G.previewDid)/to.atpota.tracker.challenge/3c", G.novemberValue)
        let m = Groups.joinModel(c, trackers: p.trackers, checkins: p.snapshot.checkins?.checkins.checkins ?? [], words: Self.words)
        #expect(m.options.isEmpty, "a public tracker cannot count in a space")
        #expect(m.checkin == nil)
        #expect(Self.same(Groups.joinSentence(c, words: Self.words),
                          "Joining shows your name and November km to the group’s members. Leave any time; what you log stays yours."))
        #expect(Groups.joinable(c.challenge, now: Self.now, cal: Self.cal), "joinable before it starts")
        #expect(!Groups.joinable(G.autumn.challenge, now: G.at(2026, 11, 5, 10), cal: Self.cal), "not after it ends")
        // Computed.
        let iso = { (key: String) in JSONValue.string(Groups.dayIso(key) ?? "") }
        #expect(!Groups.joinable(ChallengeValue(raw: ["substrate": "game"]), now: Self.now, cal: Self.cal))
        #expect(!Groups.joinable(ChallengeValue(raw: [:]), now: Self.now, cal: Self.cal))
        #expect(Groups.joinable(ChallengeValue(raw: ["substrate": "number", "endDate": iso("2026-10-18")]), now: Self.now, cal: Self.cal))
        #expect(!Groups.joinable(ChallengeValue(raw: ["substrate": "number", "endDate": iso("2026-10-17")]), now: Self.now, cal: Self.cal))
    }

    @Test func whatTheBoardShowsOfYouAndWhyYourTrackerQualifies() throws {
        let w = Self.words
        let pub = "at://did:plc:maker/to.atpota.tracker.challenge/3s"
        let iso = { (key: String) in JSONValue.string(Groups.dayIso(key) ?? "") }
        let nov: JSONObject = ["startDate": iso("2026-11-01"), "endDate": iso("2026-11-30")]
        let part: JSONObject = ["startDate": iso("2026-11-03"), "endDate": iso("2026-11-30")]
        func sentence(_ value: JSONObject) -> String { Groups.joinSentence(Self.challenge(pub, value), words: w) }
        func scope(_ s: String) -> String { "Joining is public: your name and \(s) show on the board. Leave any time; what you log stays yours." }
        #expect(Self.same(sentence(nov.merging(["substrate": "time"]) { $1 }), scope("November time")))
        #expect(sentence(nov.merging(["substrate": "number", "goal": ["type": "streak"], "template": ["unit": "km"]]) { $1 }) == scope("your days"))
        #expect(sentence(nov.merging(["substrate": "number"]) { $1 }) == scope("your progress"))
        #expect(sentence(part.merging(["substrate": "time"]) { $1 }) == scope("your time"))
        #expect(sentence(part.merging(["substrate": "number", "template": ["unit": "km"]]) { $1 }) == scope("your km"))
        #expect(Groups.qualifyWords(Self.challenge(pub, [:]), tracker: nil, words: w)
            == "What you log in this tracker counts, so you log once. It’s public and is set up the same way, so it qualifies.")
        let p = try G.preview()
        let inSpace = Self.challenge("at://did:plc:me/space/to.atpota.tracker.group/3g/did:plc:me/to.atpota.tracker.challenge/3c",
                                     ["startDate": iso("2026-10-01")])
        #expect(Self.same(Groups.qualifyWords(inSpace, tracker: try p.tracker("Run"), words: w),
                          "What you log in Run from 1 October counts, so you log once. It’s in this group and is set up the same way, so it qualifies."))
    }

    @Test func inviteOnlyTheBoardCountsOnlyThePeopleOnItsList() {
        var value = G.novemberValue
        value["allowlist"] = ["did:plc:maker", "did:plc:mira"]
        let c = Self.challenge("at://did:plc:maker/to.atpota.tracker.challenge/3x", value)
        #expect(Groups.notInvited(c, viewerDid: "did:plc:sam"), "not on the list")
        #expect(!Groups.notInvited(c, viewerDid: "did:plc:mira"), "on the list")
        #expect(Groups.notInvited(c, viewerDid: nil), "signed out is not on it")
        #expect(!Groups.notInvited(G.november, viewerDid: "did:plc:sam"), "an open challenge")
        let space = "at://did:plc:maker/space/to.atpota.tracker.group/3g"
        #expect(!Groups.notInvited(Self.challenge("\(space)/did:plc:maker/to.atpota.tracker.challenge/3c", value), viewerDid: "did:plc:sam"),
                "a group is its members")
        var empty = G.novemberValue
        empty["allowlist"] = []
        #expect(!Groups.notInvited(Self.challenge("at://x/to.atpota.tracker.challenge/e", empty), viewerDid: nil))
    }

    @Test func theMainActionNamesTheTrackerOnAChallengePage() {
        let a = { (kind: String?, label: String?) in ActionMain(kind: kind, label: label) }
        #expect(Groups.actionWords(a("start", "Start"), name: "Reading") == "Start Reading")
        #expect(Groups.actionWords(a("stop", "Stop"), name: "Reading") == "Stop Reading")
        #expect(Groups.actionWords(a("sheet", "Add a note"), name: "Garden log") == "Add a note to Garden log")
        #expect(Groups.actionWords(a("sheet", "Pick one"), name: "Mood words") == "Pick one for Mood words")
        #expect(Groups.actionWords(a("sheet", "Log Run"), name: "Run") == "Log Run", "already named")
        #expect(Groups.actionWords(a("unarchive", "Unarchive"), name: "Run") == "Unarchive Run")
        #expect(Groups.actionWords(a("milestone", "Mark Tiles done"), name: "Kitchen reno") == "Mark Tiles done")
        #expect(Groups.actionWords(nil, name: "Run") == "")
        #expect(Groups.actionWords(a("sheet", "Write an entry"), name: "Journal") == "Write in Journal")
        #expect(Groups.actionWords(a("sheet", "Log"), name: "Run x") == "Log: Run x")
        #expect(Groups.actionWords(a("sheet", "Do thing"), name: "Run") == "Do thing: Run")
        #expect(Groups.actionWords(a("sheet", "Do thing"), name: "") == "Do thing")
    }

    // MARK: - Starting one

    @Test func whatItCanCountAndHowItIsWon() throws {
        let p = try G.preview()
        let run = try p.tracker("Run")
        #expect(Groups.scratchKinds.map(\.id) == ["amount", "count", "yesno", "time", "notes"])
        #expect(Groups.scratchKinds.allSatisfy { $0.sub.utf16.count <= 21 }, "each caption fits one line of a two-up tile")
        let fromRun = Groups.metricOf(ChallengeDraft(source: .tracker, trackerUri: run.uri, start: "", end: ""), trackers: p.trackers)
        #expect(fromRun == DraftMetric(substrate: .number, inputMethod: "value", unit: "km", scale: 1, rating: nil))
        #expect(Groups.winOptions(fromRun).map(\.title) == ["Most km", "Reach a target", "Every day"])
        let scratch = { (kind: String) in Groups.metricOf(ChallengeDraft(source: .scratch, kind: kind, start: "", end: ""), trackers: []) }
        #expect(Groups.winOptions(scratch("yesno")).map(\.id) == ["daily", "most"])
        #expect(Groups.winOptions(scratch("time")).map(\.title) == ["Most time", "Reach a target", "Every day"])
        #expect(Groups.winOptions(scratch("notes")).map(\.title) == ["Most entries", "Reach a target", "Every day"])
        let metric = { (s: Substrate, input: String?, unit: String) in DraftMetric(substrate: s, inputMethod: input, unit: unit, scale: 0, rating: nil) }
        #expect(Groups.winOptions(metric(.project, nil, "")).isEmpty)
        let sources = Groups.sourceTrackers(p.trackers).map(\.tracker.name)
        #expect(sources.contains("Run") && sources.contains("Reading") && sources.contains("Kitchen reno"), "trackers it can start from")
        // Computed.
        #expect(Groups.winOptions(metric(.number, "rating", "")).map(\.id) == ["average", "daily"])
        #expect(Groups.winOptions(metric(.number, "value", "")).first?.title == "Most in total")
        #expect(Groups.winOptions(metric(.dataset, "form", "")).first?.title == "Most rows")
        #expect(Groups.winOptions(nil).isEmpty)
        #expect(Groups.targetKind(metric(.time, "clock", "")) == .hours)
        #expect(Groups.targetKind(metric(.dataset, "form", "")) == .count)
        #expect(Groups.targetKind(metric(.number, "value", "")) == .amount)
        #expect(Groups.targetKind(nil) == .amount)
        let amount = ChallengeDraft(source: .scratch, kind: "amount", unit: " km ", scale: jsNumber(.string("9")), start: "", end: "")
        #expect(Groups.metricOf(amount, trackers: []) == DraftMetric(substrate: .number, inputMethod: "value", unit: "km", scale: 6, rating: nil))
        let count = ChallengeDraft(source: .scratch, kind: "count", unit: "x", scale: 2, start: "", end: "")
        #expect(Groups.metricOf(count, trackers: []) == DraftMetric(substrate: .number, inputMethod: "counter", unit: "x", scale: 0, rating: nil))
        let time = ChallengeDraft(source: .scratch, kind: "time", unit: "h", scale: 2, start: "", end: "")
        #expect(Groups.metricOf(time, trackers: []) == DraftMetric(substrate: .time, inputMethod: "clock", unit: "", scale: 0, rating: nil))
        #expect(Groups.metricOf(ChallengeDraft(source: .scratch, kind: "bogus", start: "", end: ""), trackers: []) == nil)
        #expect(Groups.metricOf(ChallengeDraft(source: .tracker, trackerUri: "at://nope", start: "", end: ""), trackers: p.trackers) == nil)
        #expect(Groups.metricOf(ChallengeDraft(start: "", end: ""), trackers: p.trackers) == nil)
    }

    @Test func goalsForAWin() {
        let km = DraftMetric(substrate: .number, inputMethod: "value", unit: "km", scale: 1, rating: nil)
        let written = { (g: JSONObject?) in G.written(g.map(JSONValue.object)) }
        #expect(written(Groups.goalForWin("most", km)) == written(["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase"]))
        #expect(written(Groups.goalForWin("reach", km, target: "100"))
            == written(["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1000]))
        #expect(written(Groups.goalForWin("daily", km)) == written(["type": "streak", "cadence": ["frequency": "daily"]]))
        let time = DraftMetric(substrate: .time, inputMethod: "clock", unit: "", scale: 0, rating: nil)
        #expect(written(Groups.goalForWin("reach", time, target: "10")) == written(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 36000]))
        let list = DraftMetric(substrate: .list, inputMethod: "note", unit: "", scale: 0, rating: nil)
        #expect(written(Groups.goalForWin("reach", list, target: "30.7")) == written(["type": "reach", "basis": "count", "targetValue": 30]))
        // Computed.
        #expect(written(Groups.goalForWin("average", km)) == written(["type": "reach", "basis": "value", "aggregation": "mean", "direction": "increase"]))
        let scale2 = DraftMetric(substrate: .number, inputMethod: "value", unit: "", scale: 2, rating: nil)
        #expect(Groups.goalForWin("reach", scale2, target: "1.005")?["targetValue"] == .int(100))
        #expect(Groups.goalForWin("reach", km, target: "0")?["targetValue"] == .int(0))
        #expect(written(Groups.goalForWin("most", list)) == written(["type": "reach", "basis": "count"]))
        #expect(Groups.goalForWin(nil, km) == nil)
        #expect(Groups.goalForWin("reach", time, target: "1.25")?["targetValue"] == .int(4500))
        #expect(written(Groups.scratchTemplate(km)) == written(["inputMethod": "value", "unit": "km", "scale": 1]))
        #expect(written(Groups.scratchTemplate(time)) == written(["inputMethod": "clock"]))
    }

    @Test func theDraftWhatStopsItAndTheRecordItWrites() throws {
        let p = try G.preview()
        let run = try p.tracker("Run")
        let trackers = p.trackers
        let blocker = { (d: ChallengeDraft) in Groups.draftBlocker(d, trackers: trackers, now: Self.now, cal: Self.cal) }
        var d = Groups.emptyDraft(now: Self.now, cal: Self.cal)
        #expect(d.start == "2026-10-18" && d.end == "2026-11-16")
        #expect(Groups.draftBlocker(d, now: Self.now, cal: Self.cal) == "Pick what it counts.")
        d.source = .tracker
        d.trackerUri = run.uri
        #expect(blocker(d) == "Pick how it’s won.")
        d.win = "reach"
        #expect(blocker(d) == "Set a target above 0.", "the same words as the field")
        d.target = "100"
        #expect(blocker(d) == "Give it a name.")
        d.name = "  100 km in November  "
        d.start = "2026-11-01"
        d.end = "2026-10-30"
        #expect(blocker(d) == "The end is before the start.")
        d.end = "2026-11-30"
        #expect(blocker(d) == "")
        d.invitees = [Mention(did: "did:plc:mira", handle: "mira.bsky.social"), Mention(did: "did:plc:mira", handle: "")]
        let f = try #require(Groups.challengeFields(d, trackers: trackers))
        #expect(f.name == "100 km in November")
        #expect(f.substrate == .number)
        #expect(G.written(f.goal.map(JSONValue.object))
            == G.written(["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1000]))
        #expect(G.written(.object(f.template)) == G.written(["inputMethod": "value", "unit": "km", "scale": 1]))
        #expect(Groups.dayOf(f.startDate) == "2026-11-01" && Groups.dayOf(f.endDate) == "2026-11-30")
        #expect(f.allowlist == ["did:plc:mira"])
        #expect(Groups.challengeFields(d, trackers: trackers, myDid: G.previewDid)?.allowlist == [G.previewDid, "did:plc:mira"],
                "the maker is on the allowlist")
        #expect(Self.same(Groups.ruleLine(f.asValue, words: Self.words), "Reach 100 km between 1 and 30 November"))
        #expect(Self.same(Groups.draftRule(d, trackers: trackers, words: Self.words), "Reach 100 km between 1 and 30 November"))
        var group = d
        group.where = .group
        #expect(Groups.challengeFields(group, trackers: trackers)?.allowlist == nil, "a group is its members, not an allowlist")
        #expect(Groups.draftBlocker(group, trackers: trackers, now: Self.now, step: .who, cal: Self.cal) == "Name the new group, or pick one.")
        var passed = d
        passed.start = "2026-09-01"
        passed.end = "2026-10-01"
        #expect(blocker(passed) == "The end has already passed.")
        let dates = Groups.defaultDates(now: G.at(2026, 2, 15), cal: Self.cal)
        #expect(dates.start == "2026-02-15" && dates.end == "2026-03-16")
        #expect(Groups.emptyDraft(now: Self.now, cal: Self.cal) == ChallengeDraft(start: "2026-10-18", end: "2026-11-16"))
    }

    @Test func theFirstProblemNamesItsControl() throws {
        let p = try G.preview()
        let trackers = p.trackers
        var d = Groups.emptyDraft(now: Self.now, cal: Self.cal)
        d.source = .tracker
        d.trackerUri = try p.tracker("Run").uri
        let problem = { (d: ChallengeDraft, step: DraftStep?) in Groups.draftProblem(d, trackers: trackers, now: Self.now, step: step, cal: Self.cal) }
        #expect(problem(d, .rules) == DraftProblem(step: .rules, field: .win, message: "Pick how it’s won."))
        d.win = "reach"
        #expect(problem(d, .rules)?.field == .target)
        d.win = "most"
        #expect(problem(d, .rules)?.field == .name)
        d.name = "x"
        var past = d
        past.end = "2026-01-01"
        #expect(problem(past, .rules)?.field == .end)
        #expect(problem(d, .rules) == nil)
        var group = d
        group.where = .group
        #expect(problem(group, nil)?.field == .group)
        group.win = nil
        #expect(problem(group, nil)?.step == .rules, "the last step finds an earlier one")
    }

    @Test func fromScratch() throws {
        var d = Groups.emptyDraft(now: Self.now, cal: Self.cal)
        d.source = .scratch
        d.kind = "amount"
        d.unit = "km"
        d.scale = jsNumber(.string("1"))
        d.win = "most"
        d.name = "Autumn kilometres"
        d.start = "2026-10-01"
        d.end = "2026-10-31"
        let f = try #require(Groups.challengeFields(d))
        #expect(G.written(.object(f.template)) == G.written(["inputMethod": "value", "unit": "km", "scale": 1]))
        #expect(G.written(f.goal.map(JSONValue.object)) == G.written(["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase"]))
        #expect(Self.same(Groups.ruleLine(f.asValue, words: Self.words), "Most km in October"))
        var y = d
        y.kind = "yesno"
        y.unit = "ignored"
        y.win = "daily"
        let yes = try #require(Groups.challengeFields(y))
        #expect(G.written(.object(yes.template)) == G.written(["inputMethod": "toggle"]))
        #expect(Self.same(Groups.ruleLine(yes.asValue, words: Self.words), "Every day in October"))
    }

    @Test func takingPartAsYouMakeIt() {
        let spaceOf = { (t: TrackerRef) in t.space }
        let tracker = { (uri: String, space: String?, name: String, visibility: String) in
            RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.number.nsid, space: space,
                       value: ["name": .string(name), "visibility": .string(visibility)])
        }
        let pub = tracker("at://me/to.atpota.tracker.number/run", nil, "Run", "public")
        let off = tracker("at://me/to.atpota.tracker.number/mood", nil, "Mood", "unlisted")
        let grp = "at://me/space/to.atpota.tracker.group/3g"
        let inGroup = tracker("\(grp)/me/to.atpota.tracker.number/c", grp, "Crew km", "unlisted")
        let personalSpace = "at://me/space/to.atpota.tracker.personal/self"
        let personal = tracker("\(personalSpace)/me/to.atpota.tracker.number/p", personalSpace, "Resting pulse", "unlisted")
        let draft = { (where_: DraftWhere, group: String?) in ChallengeDraft(start: "", end: "", where: where_, group: group) }
        let public_ = draft(.public, nil)
        #expect(Groups.bindsAsIs(pub, public_, spaceOf: spaceOf), "a public tracker in a public challenge")
        #expect(!Groups.bindsAsIs(off, public_, spaceOf: spaceOf), "off your profile: a copy")
        #expect(Groups.bindsAsIs(inGroup, draft(.group, grp), spaceOf: spaceOf), "in its own group")
        #expect(!Groups.bindsAsIs(inGroup, draft(.group, nil), spaceOf: spaceOf), "a new group")
        #expect(!Groups.bindsAsIs(personal, public_, spaceOf: spaceOf), "a private space")
        #expect(Groups.takePartWords(pub, public_, spaceOf: spaceOf) == TakePart(label: "Take part, counting Run", description: ""))
        #expect(Groups.takePartWords(off, public_, spaceOf: spaceOf)
            == TakePart(label: "Take part with a tracker set up for it",
                        description: "Mood is off your profile, so a new public one set up the same way counts for you."))
        #expect(Groups.takePartWords(personal, public_, spaceOf: spaceOf).description
            == "Resting pulse is in a private space, so a new one set up the same way counts for you.")
        #expect(Groups.takePartWords(nil, public_, spaceOf: spaceOf) == TakePart(label: "Take part with a tracker set up for it", description: ""))
        #expect(Groups.setupLeaves(personal, public_, spaceOf: spaceOf), "a private tracker’s setup into a public challenge")
        #expect(Groups.setupLeaves(inGroup, draft(.group, "at://me/space/to.atpota.tracker.group/other"), spaceOf: spaceOf), "into another group")
        #expect(!Groups.setupLeaves(inGroup, draft(.group, grp), spaceOf: spaceOf), "its own group")
        #expect(!Groups.setupLeaves(pub, public_, spaceOf: spaceOf), "a public tracker")
    }
}
