// First run's plan: `src/utils/firstRun.js`
// (docs/ios/port/05-utils-trackers.md §5.13.2 and §3.3a; check-welcome.mjs
// 'plan').

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FirstRunTests {
    /// Ideas of the fifteen, by key.
    private static func ideas(_ keys: String...) -> [FirstRunIdea] {
        keys.compactMap { key in FirstRunIdeas.ideas.first { $0.id == "idea:\(key)" } }
    }

    private static func times(_ evening: Bool, _ morning: Bool) -> StartTimes {
        StartTimes(evening: .init(on: evening, time: "20:30"), morning: .init(on: morning, time: "07:00"))
    }

    private static let four = ideas("running", "water", "mood", "reading")

    private static func plan(_ ideas: [FirstRunIdea], _ evening: Bool, _ morning: Bool) -> CheckinPlan {
        FirstRun.planCheckins(ideas, times: times(evening, morning))
    }

    private static func keys(_ ideas: [FirstRunIdea]) -> [String] { ideas.map { String($0.id.dropFirst(5)) } }

    private static func config(_ checkins: JSONObject...) -> CheckinsValue {
        CheckinsValue(raw: ["checkins": .array(checkins.map(JSONValue.object))])
    }

    // MARK: What gets made

    private static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    /// Sunday 18 October 2026 at 20:20.
    private static let evening = at(20, 20)
    private static func at(_ hour: Int, _ minute: Int = 0) -> Date { london.make(2026, 9, 18, hour, minute) }

    private static func seeds(_ ideas: [FirstRunIdea?], _ visibility: [String: IdeaVisibility] = [:], skip: Set<String> = [],
                              _ system: UnitSystem = .metric) -> [SeedItem] {
        FirstRun.seedItems(ideas, visibility: visibility, skip: skip, now: evening, system: system, cal: london)
    }

    /// §5.13.1's seeded fields: what each idea makes, ids aside. The emoji
    /// is the idea's own (D-37; the web's, from `tracker-marks.json`'s
    /// `ideas`).
    private static let seeded: [String: String] = [
        "idea:running": #"{"name":"Running","icon":"🏃","prompt":"How far did you run?","color":"brick","inputMethod":"value","dimension":"distance","unit":"m","scale":3,"presets":[{"value":5000000,"op":"set","label":"5 km"},{"value":10000000,"op":"set","label":"10 km"}]}"#,
        "idea:water": #"{"name":"Water","icon":"💧","prompt":"How many glasses of water today?","color":"slate","inputMethod":"counter","scale":0,"unit":"glasses","goal":{"type":"streak","cadence":{"frequency":"daily","timesPerPeriod":8}}}"#,
        "idea:mood": #"{"name":"Mood","icon":"🙂","prompt":"How was today, overall?","color":"plum","inputMethod":"rating","scale":0,"rating":{"min":1,"max":5,"labels":["Awful","Low","Okay","Good","Great"]}}"#,
        "idea:reading": #"{"name":"Reading","icon":"📖","prompt":"How long did you read today?","color":"mustard","inputMethod":"clock","categories":["Fiction","Non-fiction"]}"#,
        "idea:sleep": #"{"name":"Sleep","icon":"😴","prompt":"How long did you sleep?","color":"slate","inputMethod":"value","unit":"hrs","scale":1,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":80}}"#,
        "idea:meditation": #"{"name":"Meditation","icon":"🧘","prompt":"Did you meditate today?","color":"moss","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}"#,
        "idea:workouts": #"{"name":"Workouts","icon":"🏋️","prompt":"Did you train today?","color":"kraft","inputMethod":"form","fields":[{"key":"exercise","label":"Exercise","type":"text","required":true},{"key":"sets","label":"Sets","type":"number","scale":0},{"key":"reps","label":"Reps","type":"number","scale":0},{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1}],"rollups":[{"key":"volume","expr":"sets * reps * weight","label":"Volume","dimension":"mass","unit":"g"}]}"#,
        "idea:steps": #"{"name":"Steps","icon":"👟","prompt":"How many steps today?","color":"brick","inputMethod":"value","unit":"steps","scale":0,"goal":{"type":"reach","basis":"value","aggregation":"mean","direction":"increase","targetValue":8000}}"#,
        "idea:weight": #"{"name":"Weight","icon":"⚖️","prompt":"What did you weigh this morning?","inputMethod":"value","dimension":"mass","unit":"g","scale":1}"#,
        "idea:journal": #"{"name":"Journal","icon":"📓","prompt":"Anything to write down today?","color":"kraft","inputMethod":"composer"}"#,
        "idea:stretching": #"{"name":"Stretching","icon":"🤸","prompt":"Did you stretch today?","color":"moss","inputMethod":"toggle","scale":0,"goal":{"type":"streak","cadence":{"frequency":"daily"}}}"#,
        "idea:gardening": #"{"name":"Gardening","icon":"🌱","prompt":"Anything from the garden today?","color":"moss","inputMethod":"note"}"#,
        "idea:guitar": #"{"name":"Guitar practice","icon":"🎸","prompt":"How long did you play today?","color":"plum","inputMethod":"clock","categories":[]}"#,
        "idea:coffee": #"{"name":"Coffee","icon":"☕","prompt":"How many cups of coffee today?","color":"kraft","inputMethod":"counter","scale":0,"unit":"cups"}"#,
        "idea:bluesky": #"{"name":"Bluesky posts","icon":"🦋","color":"slate","inputMethod":"value","connection":{"collection":"app.bsky.feed.post","metric":"count","connectedAt":"2026-10-18T19:20:00.000Z"},"unit":"posts","scale":0}"#,
    ]

    /// A measured one stores the same base figures whoever makes it, with no
    /// unit pinned (D-25).
    @Test(arguments: UnitSystem.allCases) func whatEachIdeaMakes(_ system: UnitSystem) {
        #expect(FirstRunIdeas.ideas.count == Self.seeded.count)
        for idea in FirstRunIdeas.ideas {
            let made = Self.seeds([idea], [:], system)
            #expect(made.count == 1 && made.first?.id == idea.id && made.first?.substrate == idea.preset.substrate)
            #expect(made.first?.fields.withoutRowIDs == StoreVectors.object(Self.seeded[idea.id] ?? "{}"), "\(idea.id)")
        }
    }

    @Test func eachPickIsMadeOnce() {
        let items = Self.seeds(Self.four + Self.ideas("bluesky", "weight", "running") + [nil],
                               ["idea:running": .public, "idea:mood": .unlisted], skip: ["idea:reading"])
        #expect(items.map(\.id) == ["idea:running", "idea:water", "idea:mood", "idea:bluesky", "idea:weight"])
        #expect(items.map { $0.fields["visibility"] } == ["public", nil, "unlisted", nil, nil])
        #expect(items.allSatisfy { $0.fields["name"] != nil && $0.fields["$type"] == nil && $0.fields["createdAt"] == nil })
        #expect(Self.seeds([]).isEmpty && Self.seeds(Self.four, skip: Set(Self.four.map(\.id))).isEmpty)
        // One typed in is a yes or no with no question of its own.
        let typed = Self.seeds([FirstRunIdeas.customIdea("Pottery class")])
        #expect(typed.first?.id == "custom:pottery class" && typed.first?.substrate == .number)
        #expect(typed.first?.fields["name"] == "Pottery class" && typed.first?.fields["inputMethod"] == "toggle")
    }

    // MARK: Which check-in asks what

    @Test func theTwoCheckins() {
        #expect(FirstRun.checkinTimes.map { [$0.id.rawValue, $0.name, $0.label, $0.time] }
            == [["evening", "Evening", "Evenings", "20:30"], ["morning", "Morning", "Mornings", "07:00"]])
        #expect(FirstRun.checkinTime(.morning).name == "Morning" && FirstRun.checkinTime(.evening).name == "Evening")
    }

    @Test func oneCheckinAsksEverything() {
        let p = Self.plan(Self.four, true, false)
        #expect(p.checkins == [PlannedCheckin(id: .evening, name: "Evening", time: "20:30", ideas: Self.four)])
        #expect(p.askable == Self.four && p.left.isEmpty && p.filled.isEmpty)
        #expect(FirstRun.joinSentence(p) == "All four join the evening check-in. You can move any of them later.")
        // An empty time is the check-in's own.
        let blank = StartTimes(evening: .init(on: true, time: ""), morning: .init(on: false, time: ""))
        #expect(FirstRun.planCheckins(Self.four, times: blank).checkins.map(\.time) == ["20:30"])
    }

    @Test func bothOnEachIdeaGoesToItsSlot() {
        let p = Self.plan(Self.four + Self.ideas("sleep", "weight"), true, true)
        #expect(p.checkins.map(\.id) == [.evening, .morning])
        #expect(p.checkins.map { Self.keys($0.ideas) } == [["running", "water", "mood", "reading"], ["sleep", "weight"]])
        #expect(FirstRun.joinSentence(p) == "Sleep and Weight join the morning check-in. The other four join the evening one. You can move any of them later.")
        // Nothing for the morning, or for the evening: one check-in.
        #expect(Self.plan(Self.four, true, true).checkins.map(\.id) == [.evening])
        let mornings = Self.plan(Self.ideas("sleep", "weight"), true, true)
        #expect(mornings.checkins.map(\.id) == [.morning])
        #expect(FirstRun.joinSentence(mornings) == "Both join the morning check-in. You can move any of them later.")
    }

    @Test func theLineUnderTheTimes() {
        #expect(FirstRun.joinSentence(Self.plan(Self.ideas("sleep"), false, true)) == "Sleep joins the morning check-in. You can move it later.")
        let none = Self.plan(Self.four, false, false)
        #expect(none.checkins.isEmpty)
        #expect(FirstRun.joinSentence(none) == "No check-in for now. Each one logs in one tap from Trackers.")
        #expect(FirstRun.joinSentence(Self.plan(Self.four + Self.ideas("bluesky"), true, false))
            == "All four join the evening check-in. Bluesky posts stays on Trackers. You can move any of them later.")
        #expect(FirstRun.joinSentence(Self.plan([], true, false)) == "")
        #expect(FirstRun.joinSentence(nil) == "")
        #expect(FirstRun.joinSentence(Self.plan(Self.ideas("water", "mood"), true, false)).hasPrefix("Both join"))
        // Only what counts itself: no check-in, whatever the times above say.
        #expect(FirstRun.joinSentence(Self.plan(Self.ideas("bluesky"), true, false))
            == "Bluesky posts stays on Trackers, with nothing for a check-in to ask.")
        // One in each, and three in the evening by name.
        #expect(FirstRun.joinSentence(Self.plan(Self.ideas("sleep", "water"), true, true))
            == "Sleep joins the morning check-in. Water joins the evening one. You can move any of them later.")
        #expect(FirstRun.joinSentence(Self.plan(Self.ideas("sleep", "water", "mood", "running"), true, true))
            == "Sleep joins the morning check-in. Water, Mood and Running join the evening one. You can move any of them later.")
    }

    // MARK: Apple Health's picks (05 §3.3a, 25 §3.1)

    @Test func whatHealthFillsInStaysOnTrackers() {
        let picks = Self.ideas("running", "steps", "water", "sleep")
        let p = FirstRun.planCheckins(picks, times: Self.times(true, false), healthFilled: ["idea:sleep", "idea:steps"])
        #expect(Self.keys(p.filled) == ["steps", "sleep"])
        #expect(Self.keys(p.askable) == ["running", "water"] && p.left.isEmpty)
        #expect(FirstRun.joinSentence(p)
            == "Both join the evening check-in. Steps and Sleep fill in from Apple Health, so they stay on Trackers. You can move any of them later.")

        let one = FirstRun.planCheckins(picks, times: Self.times(true, false), healthFilled: ["idea:sleep"])
        #expect(FirstRun.joinSentence(one)
            == "All three join the evening check-in. Sleep fills in from Apple Health, so it stays on Trackers. You can move any of them later.")

        // After the web's own line, and only where a check-in is made.
        let with = FirstRun.planCheckins(picks + Self.ideas("bluesky"), times: Self.times(true, false), healthFilled: ["idea:sleep"])
        #expect(FirstRun.joinSentence(with).contains("Bluesky posts stays on Trackers. Sleep fills in from Apple Health"))
        let off = FirstRun.planCheckins(picks, times: Self.times(false, false), healthFilled: ["idea:sleep"])
        #expect(FirstRun.joinSentence(off) == "No check-in for now. Each one logs in one tap from Trackers.")
        #expect(FirstRun.joinSentence(FirstRun.planCheckins(Self.ideas("sleep"), times: Self.times(true, false), healthFilled: ["idea:sleep"])) == "")

        // None filled in is the web's plan.
        #expect(FirstRun.planCheckins(picks, times: Self.times(true, true), healthFilled: []) == Self.plan(picks, true, true))
    }

    // MARK: First check-in

    @Test func whatFirstCheckinOpens() {
        #expect(FirstRun.firstCheckin(Self.plan(Self.four, true, false), now: Self.evening, cal: Self.london)
            == FirstCheckin(id: .evening, count: 4, sub: "4 questions, about a minute"))
        let both = Self.plan(Self.four + Self.ideas("sleep", "weight"), true, true)
        #expect(FirstRun.firstCheckin(both, now: Self.at(8), cal: Self.london)?.id == .morning)
        #expect(FirstRun.firstCheckin(both, now: Self.at(11, 59), cal: Self.london)?.id == .morning)
        #expect(FirstRun.firstCheckin(both, now: Self.at(12), cal: Self.london)?.id == .evening)
        #expect(FirstRun.firstCheckin(both, now: Self.at(14), cal: Self.london)?.id == .evening)
        // The one there is, whatever the hour.
        let one = FirstRun.firstCheckin(Self.plan(Self.ideas("sleep"), false, true), now: Self.at(20), cal: Self.london)
        #expect(one == FirstCheckin(id: .morning, count: 1, sub: "One question, under a minute"))
        #expect(FirstRun.firstCheckin(Self.plan(Self.four, true, false), now: Self.at(8), cal: Self.london)?.id == .evening)
        #expect(FirstRun.firstCheckin(Self.plan(Self.four, false, false), now: Self.evening, cal: Self.london) == nil)
        #expect(FirstRun.firstCheckin(nil, now: Self.evening, cal: Self.london) == nil)
    }

    @Test func aReplayCountsWhatTheCheckinAlreadyAsks() {
        let cfg = Self.config(["id": "evening", "name": "Evening", "trackers": ["at://me/a", "at://me/b", "at://me/c"]])
        let replay = Self.plan(Self.ideas("running"), true, false)
        let counts = FirstRun.plannedCounts(replay, uris: [:], config: cfg)
        #expect(counts == [.evening: 4])
        #expect(FirstRun.firstCheckin(replay, now: Self.evening, cal: Self.london, counts: counts)?.sub == "4 questions, about a minute")
        #expect(FirstRun.plannedCounts(replay, uris: ["idea:running": "at://me/b"], config: cfg) == [.evening: 3])
        #expect(FirstRun.plannedCounts(nil, uris: [:], config: cfg).isEmpty)
    }

    @Test func theFootsCount() {
        #expect(FirstRun.pickedWords(4) == "4 picked" && FirstRun.pickedWords(1) == "1 picked")
        #expect(FirstRun.pickedWords(0) == "Nothing picked yet")
        #expect([0, 1, 4, 10, 11].map(FirstRun.numberWord) == ["no", "one", "four", "ten", "11"])
    }

    // MARK: One idea

    @Test func whoSeesAnIdeaAtFirst() {
        let idea = { (key: String) in Self.ideas(key).first }
        #expect(FirstRun.startVisibility(idea("running"), accountDefault: .unlisted) == .unlisted)
        #expect(FirstRun.startVisibility(idea("running"), accountDefault: .public) == .public)
        #expect(FirstRun.startVisibility(nil, accountDefault: .public) == .public)
        // A health one starts on nothing, whatever the default (D-35).
        let rhr = FirstRunIdeas.ideaIndex()["preset:athlete-rhr"]
        for start in [TrackerVisibility.public, .unlisted] {
            for idea in [idea("mood"), idea("weight"), idea("sleep"), FirstRunIdeas.customIdea("migraines"), rhr] {
                #expect(idea != nil && FirstRun.startVisibility(idea, accountDefault: start) == nil)
            }
        }
        #expect(FirstRunIdeas.ideas.filter { FirstRun.startVisibility($0, accountDefault: .public) == nil }.map(\.label) == ["Mood", "Sleep", "Weight"])
    }

    @Test func aReplayKnowsWhatItAlreadyTracks() {
        func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject) -> TrackerRef {
            TrackerRef(uri: "at://me/\(substrate.collection.nsid)/\(rkey)", rkey: rkey, collection: substrate.collection.nsid, value: value)
        }
        let trackers = [
            tracker(.number, "1", ["name": " water "]),
            tracker(.number, "2", ["name": "Mood", "archivedAt": "2026-01-01T00:00:00Z"]),
            tracker(.list, "3", ["name": "Running"]),
            tracker(.time, "4", ["name": "GUITAR \t practice"]),
        ]
        let idea = { (key: String) in Self.ideas(key).first }
        #expect(FirstRun.alreadyTracking(idea("water"), trackers) == trackers[0])
        #expect(FirstRun.alreadyTracking(idea("guitar"), trackers) == trackers[3])
        // An archived one doesn't count, nor another kind under the name.
        #expect(FirstRun.alreadyTracking(idea("mood"), trackers) == nil)
        #expect(FirstRun.alreadyTracking(idea("running"), trackers) == nil)
        #expect(FirstRun.alreadyTracking(nil, trackers) == nil && FirstRun.alreadyTracking(idea("water"), []) == nil)
    }

    // MARK: The areas

    /// check-welcome's "first run's areas from D0a's real ideas".
    @Test func theAreasFromWhatWasPicked() throws {
        let index = FirstRunIdeas.ideaIndex()
        func pick(_ ids: String...) throws -> [String] { try ids.map { try #require(index[$0]).id } }
        func names(_ ids: [String]) -> [String] { Areas.firstRunAreas(ids).map(\.name) }
        let (workout, strength, sleep) = ("preset:athlete-workout", "preset:athlete-strength", "idea:sleep")
        #expect(try Areas.firstRunAreas(pick(strength, workout)) == [
            FirstRunArea(templateId: "athlete", name: "Training", presetIds: ["athlete-workout", "athlete-strength"], ideaIds: [workout, strength]),
        ])
        #expect(try names(pick(workout)).isEmpty && names(pick(workout, sleep)).isEmpty)
        let kept = try pick(workout, strength, "preset:parent-read", "preset:parent-dinner", "preset:student-study", "preset:student-hours", sleep)
        let three = Areas.firstRunAreas(kept)
        #expect(three.map(\.name) == ["Training", "Family", "Study"] && three.allSatisfy { $0.ideaIds.contains(sleep) })
        #expect(three.first?.ideaIds == [workout, strength, sleep])
        #expect(try names(pick(workout, strength, "preset:parent-read", sleep)) == ["Training"])
        #expect(try Areas.firstRunAreas(pick("idea:coffee", "preset:wine-journal")).map(\.ideaIds) == [["preset:wine-journal", "idea:coffee"]])
        let typed = try #require(FirstRunIdeas.customIdea("Pottery")).id
        #expect(try Areas.firstRunAreas([typed] + pick("idea:running", workout, strength)).map(\.ideaIds) == [[workout, strength]])
        #expect(try names([typed] + pick("idea:running", workout)).isEmpty)
        #expect(try names(pick("idea:water", sleep, "idea:mood", "idea:meditation", "idea:steps")).isEmpty)

        // And the one line about them.
        func line(_ ids: [String]) -> String { Areas.firstRunAreasLine(Areas.firstRunAreas(ids), kept: ids) }
        #expect(try line(pick(workout)) == "" && line(pick(workout, strength)) == "They go in one area: Training.")
        #expect(try line(pick(workout, strength, "preset:reader-daily", "preset:reader-shelf")) == "They go in two areas: Training and Reading.")
        #expect(line(kept) == "They go in three areas: Training, Family and Study.")
        #expect(try line(pick(workout, strength, "idea:water")) == "Two of them go in one area: Training.")
    }

    @Test func areaWritesMakeOrExtendEachAreaNeverTwice() throws {
        let me = "did:plc:me"
        let pub = { (collection: String, rkey: String) in "at://\(me)/app.ethogram.\(collection)/\(rkey)" }
        let personal = try #require(SpaceURI.build(authority: me, type: "app.ethogram.personal", skey: "self"))
        let group = try #require(SpaceURI.build(authority: me, type: "app.ethogram.group", skey: "3kgroup"))
        func inSpace(_ space: String, _ rkey: String, _ collection: String = "number") throws -> String {
            try #require(SpaceURI.buildRecord(spaceUri: space, authorDid: me, collection: "app.ethogram.\(collection)", rkey: rkey))
        }
        let (workout, strength, sleep) = ("preset:athlete-workout", "preset:athlete-strength", "idea:sleep")
        let three = Areas.firstRunAreas([strength, sleep, workout])
        let (w1, s1, z1) = (pub("number", "w1"), pub("dataset", "s1"), pub("number", "z1"))
        let uris = [strength: s1, workout: w1, sleep: z1]

        // The template's order, not the order picked.
        #expect(FirstRun.areaWrites(three, uris: uris)
            == [AreaWrite(templateId: "athlete", name: "Training", members: [w1, s1, z1], into: nil)])
        #expect(FirstRun.areaWrites(three, uris: [workout: w1, strength: s1]).map(\.members) == [[w1, s1]])
        #expect(FirstRun.areaWrites(three, uris: [workout: w1]).isEmpty)
        #expect(FirstRun.areaWrites(three, uris: [workout: w1, strength: w1]).isEmpty)
        #expect(FirstRun.areaWrites(nil, uris: uris).isEmpty)

        // One in the personal space, only where its part can be written.
        let pulse = try inSpace(personal, "pulse")
        let withPrivate = [workout: w1, strength: s1, sleep: pulse]
        #expect(FirstRun.areaWrites(three, uris: withPrivate).map(\.members) == [[w1, s1]])
        #expect(FirstRun.areaWrites(three, uris: withPrivate, partSpace: personal).map(\.members) == [[w1, s1, pulse]])
        #expect(FirstRun.areaWrites(three, uris: [workout: w1, strength: pulse]).isEmpty)
        // One in a group's space, never.
        let crew = try inSpace(group, "crew")
        for space in [nil, personal, group] {
            #expect(FirstRun.areaWrites(three, uris: [workout: w1, strength: s1, sleep: crew], partSpace: space).map(\.members) == [[w1, s1]])
        }

        func folder(_ uri: String, _ name: String, space: String? = nil) -> FolderRef {
            FolderRef(uri: uri, rkey: "f", collection: "app.ethogram.folder", space: space, value: ["name": .string(name), "members": []])
        }
        let training = folder(pub("folder", "f1"), "  training ")
        let descriptor = folder(try inSpace(group, "d1", "folder"), "Training", space: group)
        let other = folder(pub("folder", "f2"), "Training plan")
        #expect(FirstRun.areaWrites(three, uris: uris, folders: [descriptor, other, training]).map(\.into) == [training])
        #expect(FirstRun.areaWrites(three, uris: uris, folders: [descriptor, other]).map(\.into) == [nil])
    }

    // MARK: The check-ins

    private static let uris = [
        "idea:running": "at://me/n/run", "idea:water": "at://me/n/water", "idea:mood": "at://me/n/mood",
        "idea:reading": "at://me/t/read", "idea:sleep": "at://me/n/sleep",
    ]

    @Test func checkinWritesNeverMakeASecondEvening() {
        let p = Self.plan(Self.four + Self.ideas("sleep"), true, true)
        #expect(FirstRun.checkinWrites(p, uris: Self.uris, config: nil) == [
            CheckinWrite(op: .create, planId: .evening, id: "evening", name: "Evening", time: "20:30",
                         trackers: ["at://me/n/run", "at://me/n/water", "at://me/n/mood", "at://me/t/read"]),
            CheckinWrite(op: .create, planId: .morning, id: "morning", name: "Morning", time: "07:00", trackers: ["at://me/n/sleep"]),
        ])
        let cfg = Self.config(["id": "evening", "name": "Evening", "trackers": ["at://me/n/water", "at://me/n/old"]])
        #expect(FirstRun.checkinWrites(p, uris: Self.uris, config: cfg).first
            == CheckinWrite(op: .update, planId: .evening, id: "evening", name: "Evening", time: "20:30",
                            trackers: ["at://me/n/water", "at://me/n/old", "at://me/n/run", "at://me/n/mood", "at://me/t/read"], added: 3))
        let named = FirstRun.checkinWrites(p, uris: Self.uris, config: Self.config(["id": "abc123", "name": " morning ", "trackers": []]))
        #expect(named.last?.op == .update && named.last?.id == "abc123" && named.last?.planId == .morning)
        #expect(FirstRun.checkinWrites(p, uris: [:], config: nil).isEmpty)
        #expect(FirstRun.checkinWrites(nil, uris: Self.uris, config: nil).isEmpty)
        // Nothing new to ask: the write still names the check-in it has.
        let all = Self.config(["id": "evening", "name": "Evening", "trackers": .array(Self.uris.values.map(JSONValue.string))])
        #expect(FirstRun.checkinWrites(p, uris: Self.uris, config: all).first?.added == 0)
        // One tracker under two ideas is asked once; a value that is no
        // record is left out.
        let twice = ["idea:running": "at://me/n/run", "idea:water": "at://me/n/run", "idea:mood": "x"]
        #expect(FirstRun.checkinWrites(p, uris: twice, config: nil).map(\.trackers) == [["at://me/n/run"]])
    }

    @Test func aReplayStartsFromTheCheckinsItHas() {
        typealias Slot = StartTimes.Slot
        #expect(FirstRun.startTimes(nil)
            == StartTimes(evening: Slot(on: true, time: "20:30"), morning: Slot(on: false, time: "07:00")))
        let twice: JSONValue = ["kind": "times", "count": 1]
        let both = Self.config(["id": "evening", "name": "Evening", "trackers": [], "schedule": twice],
                               ["id": "m1", "name": "Morning", "trackers": [], "schedule": twice])
        let device = CheckinDeviceLookup.map(["evening": CheckinDevice(times: ["21:15"]), "m1": CheckinDevice(times: ["06:45"])])
        let starts = FirstRun.startTimes(both, deviceFor: device)
        #expect(starts == StartTimes(evening: Slot(on: true, time: "21:15"), morning: Slot(on: true, time: "06:45")))
        // Only a Morning: that one ticked, at the default with no times here.
        let onlyMorning = Self.config(["id": "morning", "name": "Morning", "trackers": [], "schedule": twice])
        #expect(FirstRun.startTimes(onlyMorning)
            == StartTimes(evening: Slot(on: false, time: "20:30"), morning: Slot(on: true, time: "07:00")))
        // A random Evening lends no time.
        let random = Self.config(["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "random", "count": 3]])
        #expect(FirstRun.startTimes(random, deviceFor: .map(["evening": CheckinDevice(times: ["11:00"])])).evening == Slot(on: true, time: "20:30"))
        #expect(FirstRun.existingCheckin(both, .morning)?.id == "m1")
        #expect(FirstRun.existingCheckin(nil, .evening) == nil)
        // One without an id is nobody's.
        #expect(FirstRun.existingCheckin(Self.config(["name": "Evening"]), .evening) == nil)

        // Sleep joins the Morning the account has.
        let p = FirstRun.planCheckins(Self.ideas("sleep", "running"), times: starts)
        #expect(p.checkins.map(\.id) == [.evening, .morning] && p.checkins.map { Self.keys($0.ideas) } == [["running"], ["sleep"]])
    }

    @Test func thisDevicesTimesOnlyWhenTheyChange() {
        func write(_ op: CheckinWrite.Op, _ time: String) -> CheckinWrite {
            CheckinWrite(op: op, planId: .evening, id: "evening", name: "Evening", time: time, trackers: [])
        }
        func checkin(_ kind: String) -> CheckinDef { CheckinDef(raw: ["id": "x", "schedule": ["kind": .string(kind)]]) }
        let times = checkin("times")
        #expect(FirstRun.deviceTimesWrite(write(.create, "20:30"), existing: nil, current: []) == ["20:30"])
        #expect(FirstRun.deviceTimesWrite(write(.update, "12:00"), existing: times, current: ["12:00", "20:30"]) == nil)
        #expect(FirstRun.deviceTimesWrite(write(.update, "12:30"), existing: times, current: ["12:00", "20:30"]) == ["12:30", "20:30"])
        #expect(FirstRun.deviceTimesWrite(write(.update, "20:30"), existing: times, current: []) == ["20:30"])
        #expect(FirstRun.deviceTimesWrite(write(.update, "20:30"), existing: times, current: nil) == ["20:30"])
        #expect(FirstRun.deviceTimesWrite(write(.update, "20:30"), existing: checkin("random"), current: []) == nil)
        #expect(FirstRun.deviceTimesWrite(write(.update, "20:30"), existing: checkin("anytime"), current: ["09:00"]) == nil)
        #expect(FirstRun.deviceTimesWrite(write(.update, "20:30"), existing: nil, current: []) == nil)
        #expect(FirstRun.deviceTimesWrite(write(.create, ""), existing: nil, current: []) == nil)
        #expect(FirstRun.deviceTimesWrite(nil, existing: nil, current: []) == nil)
    }
}
