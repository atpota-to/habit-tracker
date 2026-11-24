import Foundation
import Testing
@testable import TrackerKit

/// `FirstRun` against utils/firstRun.js: 05 §5.13.2's vectors (check-welcome's
/// plan groups), 25 §3.1's words for the picks Apple Health fills in, the
/// seeded fields of every chip (`js-catalogues-ideas.json`'s `seeded`), then
/// the web's answers row by row (`js-home-firstrun.json`).
@Suite struct FirstRunTests {
    private typealias X = JSHomeFixture
    private static let cal = X.cal

    private static func idea(_ key: String) throws -> FirstRunIdea {
        try #require(FirstRunIdeas.ideas.first { $0.key == key }, "no idea \(key)")
    }

    private static func four() throws -> [FirstRunIdea] {
        try ["running", "water", "mood", "reading"].map(idea)
    }

    private static func times(_ evening: Bool, _ morning: Bool) -> StartTimes {
        StartTimes(evening: .init(on: evening, time: "20:30"), morning: .init(on: morning, time: "07:00"))
    }

    private static func at(_ h: Int, _ m: Int = 0) -> Date {
        cal.make(2026, 9, 18, h, m)
    }

    private static func config(_ checkins: [JSONObject]) -> CheckinsValue {
        CheckinsValue(raw: ["checkins": .array(checkins.map(JSONValue.object))])
    }

    // MARK: - 05 §5.13.2: the plan and its words

    @Test func theCheckinsAndTheirSentence() throws {
        let four = try Self.four()
        let p1 = FirstRun.planCheckins(four, times: Self.times(true, false))
        #expect(p1.checkins.map { [$0.id, "\($0.ideas.count)", $0.time] } == [["evening", "4", "20:30"]])
        #expect(FirstRun.joinSentence(p1) == "All four join the evening check-in. You can move any of them later.")
        let p2 = FirstRun.planCheckins(four + [try Self.idea("sleep"), try Self.idea("weight")], times: Self.times(true, true))
        #expect(p2.checkins.map { [$0.id] + $0.ideas.compactMap(\.key) }
            == [["evening", "running", "water", "mood", "reading"], ["morning", "sleep", "weight"]])
        #expect(FirstRun.joinSentence(p2)
            == "Sleep and Weight join the morning check-in. The other four join the evening one. You can move any of them later.")
        #expect(FirstRun.planCheckins(four, times: Self.times(true, true)).checkins.map(\.id) == ["evening"])
        let p4 = FirstRun.planCheckins([try Self.idea("sleep")], times: Self.times(false, true))
        #expect(FirstRun.joinSentence(p4) == "Sleep joins the morning check-in. You can move it later.")
        let p5 = FirstRun.planCheckins(four, times: Self.times(false, false))
        #expect(p5.checkins.isEmpty)
        #expect(FirstRun.joinSentence(p5) == "No check-in for now. Each one logs in one tap from Trackers.")
        let p6 = FirstRun.planCheckins(four + [try Self.idea("bluesky")], times: Self.times(true, false))
        #expect(FirstRun.joinSentence(p6) == "All four join the evening check-in. Bluesky posts stays on Trackers. You can move any of them later.")
        #expect(FirstRun.joinSentence(FirstRun.planCheckins([], times: Self.times(true, false))) == "")
        #expect(FirstRun.joinSentence(FirstRun.planCheckins([try Self.idea("water"), try Self.idea("mood")], times: Self.times(true, false)))
            .hasPrefix("Both join"))
        for p in [p1, p2, p4, p5, p6] { #expect(!FirstRun.joinSentence(p).contains("\u{2014}"), "no em dash") }
    }

    @Test func theFirstCheckinAndItsCount() throws {
        let four = try Self.four()
        let p = FirstRun.planCheckins(four, times: Self.times(true, false))
        #expect(FirstRun.firstCheckin(p, now: Self.at(20, 20), cal: Self.cal) == FirstCheckin(id: "evening", count: 4, sub: "4 questions, about a minute"))
        let both = FirstRun.planCheckins(four + [try Self.idea("sleep"), try Self.idea("weight")], times: Self.times(true, true))
        #expect(FirstRun.firstCheckin(both, now: Self.at(8), cal: Self.cal)?.id == "morning")
        #expect(FirstRun.firstCheckin(both, now: Self.at(14), cal: Self.cal)?.id == "evening")
        let sleep = FirstRun.planCheckins([try Self.idea("sleep")], times: Self.times(false, true))
        #expect(FirstRun.firstCheckin(sleep, now: Self.at(20), cal: Self.cal)?.sub == "One question, under a minute")
        #expect(FirstRun.firstCheckin(FirstRun.planCheckins(four, times: Self.times(false, false)), now: Self.at(20), cal: Self.cal) == nil)
        let cfg = Self.config([["id": "evening", "name": "Evening", "trackers": ["at://me/a", "at://me/b", "at://me/c"]]])
        let replay = FirstRun.planCheckins([try Self.idea("running")], times: Self.times(true, false))
        #expect(FirstRun.plannedCounts(replay, uris: [], config: cfg) == ["evening": 4])
        let counts = FirstRun.plannedCounts(replay, uris: [], config: cfg)
        #expect(FirstRun.firstCheckin(replay, now: Self.at(20, 20), cal: Self.cal, counts: counts)?.sub == "4 questions, about a minute")
        #expect(FirstRun.plannedCounts(replay, uris: [("idea:running", "at://me/b")], config: cfg)["evening"] == 3)
        #expect(FirstRun.pickedWords(4) == "4 picked")
        #expect(FirstRun.pickedWords(0) == "Nothing picked yet")
    }

    @Test func whoSeesEachOne() throws {
        #expect(FirstRun.startVisibility(try Self.idea("running"), nil) == .unlisted)
        #expect(FirstRun.startVisibility(try Self.idea("running"), .public) == .public)
        #expect(FirstRun.startVisibility(try Self.idea("mood"), .public) == .unlisted)
        #expect(FirstRun.startVisibility(try Self.idea("weight"), .public) == .unlisted)
    }

    @Test func seedItemsThroughTheNewTrackerProducer() throws {
        let now = Self.at(20, 20)
        let ideas = try Self.four() + [try Self.idea("bluesky"), try Self.idea("weight"), try Self.idea("running")]
        let items = FirstRun.seedItemsFor(ideas, visibility: [("idea:running", .public), ("idea:mood", .unlisted)], skip: ["idea:reading"], now: now,
                                          cal: Self.cal, newId: { "new" })
        #expect(items.map(\.id) == ["idea:running", "idea:water", "idea:mood", "idea:bluesky", "idea:weight"])
        func fields(_ id: String) throws -> JSONObject { try #require(items.first { $0.id == id }).fields }
        #expect(try fields("idea:running")["visibility"] == "public")
        #expect(try fields("idea:mood")["visibility"] == "unlisted")
        #expect(try fields("idea:water")["visibility"] == nil)
        #expect(try fields("idea:running")["prompt"] == "How far did you run?")
        #expect(try fields("idea:running")["scale"] == 1)
        #expect(try fields("idea:running")["presets"]?.arrayValue?.count == 2)
        #expect(try fields("idea:mood")["rating"] == ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]])
        let connection = try fields("idea:bluesky")["connection"]?.objectValue
        #expect(connection?["collection"] == "app.bsky.feed.post")
        #expect(connection?["connectedAt"] == .string(ISOTime.string(now)))
        #expect(items.allSatisfy { !($0.fields["name"]?.stringValue ?? "").isEmpty && $0.fields["$type"] == nil && $0.fields["createdAt"] == nil })
    }

    @Test func checkinWritesNeverMakeASecondEvening() throws {
        let p = FirstRun.planCheckins(try Self.four() + [try Self.idea("sleep")], times: Self.times(true, true))
        let uris: [(id: String, uri: String)] = [("idea:running", "at://me/n/run"), ("idea:water", "at://me/n/water"), ("idea:mood", "at://me/n/mood"),
                                                 ("idea:reading", "at://me/t/read"), ("idea:sleep", "at://me/n/sleep")]
        #expect(FirstRun.checkinWrites(p, uris: uris, config: nil).map { [$0.op.rawValue, $0.id, "\($0.trackers.count)", $0.time] }
            == [["create", "evening", "4", "20:30"], ["create", "morning", "1", "07:00"]])
        let cfg = Self.config([["id": "evening", "name": "Evening", "trackers": ["at://me/n/water", "at://me/n/old"]]])
        #expect(FirstRun.checkinWrites(p, uris: uris, config: cfg).first == CheckinWrite(
            op: .update, planId: "evening", id: "evening", name: "Evening", time: "20:30",
            trackers: ["at://me/n/water", "at://me/n/old", "at://me/n/run", "at://me/n/mood", "at://me/t/read"], added: 3))
        let named = FirstRun.checkinWrites(p, uris: uris, config: Self.config([["id": "abc123", "name": " morning ", "trackers": []]]))
        #expect(named.count == 2 && named[1].op == .update && named[1].id == "abc123")
        #expect(FirstRun.checkinWrites(p, uris: [], config: nil).isEmpty)
        // A later pair for the same id wins, as `map.set` does.
        #expect(FirstRun.checkinWrites(p, uris: uris + [("idea:sleep", "at://me/n/sleep-2")], config: nil).last?.trackers == ["at://me/n/sleep-2"])
    }

    /// Two typed ideas whose ids differ only in their normal form (`É`
    /// composed and decomposed) are two ideas to firstRun.js, which keys its
    /// `Map`s and objects by code unit: both are seeded, both are asked and
    /// both are counted. firstRun.js's answers (Node 22, Europe/London).
    @Test func ideasThatDifferOnlyInNormalFormAreTwo() throws {
        let a = try #require(FirstRunIdeas.customIdea("\u{C9}vening walk"))
        let b = try #require(FirstRunIdeas.customIdea("E\u{301}vening walk"))
        #expect(!JSText.utf8Equal(a.id, b.id))
        let plan = FirstRun.planCheckins([a, b], times: Self.times(true, false))
        #expect(plan.checkins.map { $0.ideas.count } == [2])
        let uris = [(id: a.id, uri: "at://me/n/walk-a"), (id: b.id, uri: "at://me/n/walk-b")]
        #expect(FirstRun.checkinWrites(plan, uris: uris, config: nil) == [
            CheckinWrite(op: .create, planId: "evening", id: "evening", name: "Evening", time: "20:30", trackers: ["at://me/n/walk-a", "at://me/n/walk-b"]),
        ])
        #expect(FirstRun.plannedCounts(plan, uris: [], config: nil) == ["evening": 2])
        #expect(FirstRun.plannedCounts(plan, uris: uris, config: nil) == ["evening": 2])
        let counts = FirstRun.plannedCounts(plan, uris: [], config: nil)
        #expect(FirstRun.firstCheckin(plan, now: Self.at(20, 20), cal: Self.cal, counts: counts)
            == FirstCheckin(id: "evening", count: 2, sub: "2 questions, under a minute"))
        let now = Self.at(20, 20)
        let items = FirstRun.seedItemsFor([a, b], visibility: [(a.id, .public), (b.id, .unlisted)], now: now, cal: Self.cal, newId: { "new" })
        #expect(items.map { [$0.id, $0.fields["visibility"]?.stringValue ?? "-", $0.fields["name"]?.stringValue ?? "-"] }
            == [[a.id, "public", a.label], [b.id, "unlisted", b.label]])
        #expect(items.map(\.id).map { Array($0.utf8) } == [Array(a.id.utf8), Array(b.id.utf8)])
        let skipped = FirstRun.seedItemsFor([a, b], visibility: [(a.id, .public)], skip: [b.id], now: now, cal: Self.cal, newId: { "new" })
        #expect(skipped.count == 1 && JSText.utf8Equal(skipped[0].id, a.id) && skipped[0].fields["visibility"] == "public")
    }

    @Test func aReplayKnowsWhatItAlreadyTracks() throws {
        func t(_ substrate: Substrate, _ uri: String, _ value: JSONObject) -> TrackerRef {
            RepoRecord(uri: uri, rkey: "x", collection: substrate.collection.nsid, value: value)
        }
        let trackers = [
            t(.number, "at://me/n/1", ["name": " water "]),
            t(.number, "at://me/n/2", ["name": "Mood", "archivedAt": "2026-01-01T00:00:00Z"]),
            t(.list, "at://me/l/3", ["name": "Running"]),
        ]
        #expect(FirstRun.alreadyTracking(try Self.idea("water"), trackers)?.uri == "at://me/n/1")
        #expect(FirstRun.alreadyTracking(try Self.idea("mood"), trackers) == nil)
        #expect(FirstRun.alreadyTracking(try Self.idea("running"), trackers) == nil)
    }

    @Test func aReplayStartsFromTheCheckinsItHas() throws {
        func dev(_ map: [String: [String]]) -> CheckinDeviceLookup { .map(map.mapValues { CheckinDevice(times: $0) }) }
        #expect(FirstRun.startTimes(nil, deviceFor: dev([:])) == StartTimes(evening: .init(on: true, time: "20:30"), morning: .init(on: false, time: "07:00")))
        let both = Self.config([["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "times", "count": 1]],
                                ["id": "m1", "name": "Morning", "trackers": [], "schedule": ["kind": "times", "count": 1]]])
        #expect(FirstRun.startTimes(both, deviceFor: dev(["evening": ["21:15"], "m1": ["06:45"]]))
            == StartTimes(evening: .init(on: true, time: "21:15"), morning: .init(on: true, time: "06:45")))
        let onlyMorning = Self.config([["id": "morning", "name": "Morning", "trackers": [], "schedule": ["kind": "times", "count": 1]]])
        #expect(FirstRun.startTimes(onlyMorning, deviceFor: dev([:]))
            == StartTimes(evening: .init(on: false, time: "20:30"), morning: .init(on: true, time: "07:00")))
        let randomEvening = Self.config([["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "random", "count": 3]]])
        #expect(FirstRun.startTimes(randomEvening, deviceFor: dev(["evening": ["11:00"]])).evening.time == "20:30")
        #expect(FirstRun.existingCheckin(both, "morning")?.id == "m1")
        #expect(FirstRun.existingCheckin(nil, "evening") == nil)
        let plan = FirstRun.planCheckins([try Self.idea("sleep"), try Self.idea("running")], times: FirstRun.startTimes(both, deviceFor: dev([:])))
        #expect(plan.checkins.map { [$0.id] + $0.ideas.compactMap(\.key) } == [["evening", "running"], ["morning", "sleep"]])
    }

    @Test func thisDevicesTimesOnlyWhenTheyChange() {
        let times = CheckinDef(raw: ["id": "evening", "name": "Evening", "schedule": ["kind": "times", "count": 2]])
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .create, time: "20:30"), existing: nil) == ["20:30"])
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .update, time: "12:00"), existing: times, current: ["12:00", "20:30"]) == nil)
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .update, time: "12:30"), existing: times, current: ["12:00", "20:30"]) == ["12:30", "20:30"])
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .update, time: "20:30"), existing: times, current: []) == ["20:30"])
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .update, time: "20:30"), existing: CheckinDef(raw: ["id": "x", "schedule": ["kind": "random"]])) == nil)
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .update, time: "20:30"), existing: CheckinDef(raw: ["id": "x", "schedule": ["kind": "anytime"]]),
                                          current: ["09:00"]) == nil)
        #expect(FirstRun.deviceTimesWrite(nil, existing: times) == nil)
        #expect(FirstRun.deviceTimesWrite(CheckinWrite(op: .create, time: ""), existing: nil) == nil)
    }

    @Test func numberWords() {
        #expect((0...11).map(FirstRun.numberWord) == ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "11"])
        #expect(FirstRun.numberWord(-1) == "-1")
        #expect(FirstRun.checkinTimes.map(\.id) == ["evening", "morning"])
        #expect(FirstRun.evening == CheckinTimeDef(id: "evening", name: "Evening", label: "Evenings", time: "20:30"))
        #expect(FirstRun.morning == CheckinTimeDef(id: "morning", name: "Morning", label: "Mornings", time: "07:00"))
    }

    // MARK: - 25 §3.1: the picks Apple Health fills in

    @Test func picksAppleHealthFillsInStayOnTrackers() throws {
        let steps = try Self.idea("steps")
        let sleep = try Self.idea("sleep")
        let four = try Self.four()
        let one = FirstRun.planCheckins(four + [steps], times: Self.times(true, false), healthFilled: [steps.id])
        #expect(one.health.map(\.id) == [steps.id])
        #expect(!one.checkins.flatMap(\.ideas).contains { $0.id == steps.id })
        #expect(FirstRun.joinSentence(one)
            == "All four join the evening check-in. Steps fills in from Apple Health, so it stays on Trackers. You can move any of them later.")
        let two = FirstRun.planCheckins(four + [steps, sleep, try Self.idea("bluesky")], times: Self.times(true, true), healthFilled: [steps.id, sleep.id])
        #expect(two.checkins.map(\.id) == ["evening"], "Sleep would have been the morning's: filled in, the evening asks the rest")
        #expect(FirstRun.joinSentence(two) == "All four join the evening check-in. Bluesky posts stays on Trackers. "
            + "Steps and Sleep fill in from Apple Health, so they stay on Trackers. You can move any of them later.")
        // With none, it is the JS's plan.
        #expect(FirstRun.planCheckins(four + [steps], times: Self.times(true, false), healthFilled: [])
            == FirstRun.planCheckins(four + [steps], times: Self.times(true, false)))
    }

    // MARK: - The web's answers, row by row

    /// For every chip, `seedItemsFor([idea])`'s fields are firstRun.js's
    /// (`js-catalogues-ideas.json`, 05 §5.13.1), the random ids aside.
    @Test func everyChipSeedsWhatTheJSSeeds() throws {
        let root = try X.load("js-catalogues-ideas")
        let now = JSTime.date(ms: Double(try #require(root["now"]?.intValue)))
        var m = Mismatches()
        for row in root["made"]?.arrayValue ?? [] {
            let made = try #require(row.objectValue)
            let id = try #require(made["id"]?.stringValue)
            let idea = try #require(FirstRunIdeas.ideas.first { $0.id == id })
            let item = try #require(FirstRun.seedItemsFor([idea], now: now, cal: Self.cal, newId: { "new" }).first)
            m.check(JSONValue.object(JSCataloguesFixture.withoutRowIds(item.fields)), made["seeded"] ?? .null, "\(id) seeded")
            m.check(item.substrate, idea.preset.substrate, "\(id) substrate")
        }
        m.report("seedItemsFor of every chip")
    }

    @Test func thePlanAsTheJSMakesIt() throws {
        let root = try X.load("js-home-firstrun")
        let customs = (root["customs"]?.arrayValue ?? []).compactMap { FirstRunIdeas.customIdea($0.stringValue) }
        let index = FirstRunIdeas.ideaIndex(customs)
        func ideas(_ json: JSONValue) throws -> [FirstRunIdea] {
            try (json.arrayValue ?? []).map { item in
                let id = try #require(item.stringValue)
                return try #require(index[id], "no idea \(id)")
            }
        }
        func ids(_ list: [FirstRunIdea]) -> JSONValue { X.strings(list.map(\.id)) }
        /// `[idea id, value]` pairs, as the exporter writes `Object.entries`.
        func pairs(_ json: JSONValue) -> [(id: String, value: String)] {
            (json.arrayValue ?? []).compactMap { pair in
                guard let p = pair.arrayValue, p.count == 2, let id = p[0].stringValue, let value = p[1].stringValue else { return nil }
                return (id, value)
            }
        }
        func config(_ json: JSONValue) -> CheckinsValue? {
            json.objectValue?["value"]?.objectValue.map(CheckinsValue.init(raw:))
        }
        var m = Mismatches()
        /// The two as JSON text, so a string is compared by code unit (two
        /// ids in different normal forms are two), not as Swift's `==` would.
        func same(_ got: JSONValue, _ want: JSONValue, _ row: String) throws {
            m.checkText(String(decoding: try TrackerJSON.encode(got), as: UTF8.self), String(decoding: try TrackerJSON.encode(want), as: UTF8.self), row)
        }
        for (i, row) in (root["plans"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let picked = try ideas(r[0])
            let t = try #require(r[1].arrayValue)
            let times = StartTimes(evening: .init(on: t[0] == .bool(true), time: t[1].stringValue ?? ""),
                                   morning: .init(on: t[2] == .bool(true), time: t[3].stringValue ?? ""))
            let health = (r[2].arrayValue ?? []).compactMap(\.stringValue)
            let plan = FirstRun.planCheckins(picked, times: times, healthFilled: health)
            let what = "plan #\(i)"
            try same(JSONValue.array(plan.checkins.map { .array([.string($0.id), .string($0.name), .string($0.time), ids($0.ideas)]) }), r[3],
                    "\(what) checkins")
            try same(ids(plan.left), r[4], "\(what) left")
            try same(ids(plan.askable), r[5], "\(what) askable")
            try same(ids(plan.health), ids(picked.filter { idea in health.contains { JSText.utf8Equal($0, idea.id) } }), "\(what) health")
            // The JS's sentence has no Apple Health line: it goes after what stays on Trackers.
            var want = r[6].stringValue ?? ""
            if !plan.health.isEmpty, !plan.checkins.isEmpty {
                let line = HealthWords.firstRunJoin(plan.health.map(\.label))
                if let tail = want.range(of: " You can move") {
                    want = String(want[..<tail.lowerBound]) + " " + line + String(want[tail.lowerBound...])
                }
            }
            m.checkText(FirstRun.joinSentence(plan), want, "\(what) joinSentence")
            let counts = (r[8].objectValue ?? [:]).compactMapValues(\.intValue)
            let hours = [(7, 0), (11, 59), (12, 0), (20, 20)].map { Self.at($0.0, $0.1) }
            let firsts: [JSONValue] = hours.map { h in
                FirstRun.firstCheckin(plan, now: h, cal: Self.cal, counts: counts).map { .array([.string($0.id), .int($0.count), .string($0.sub)]) } ?? .null
            }
            try same(JSONValue.array(firsts), r[7], "\(what) firstCheckin")
            let uris = pairs(r[9]).map { (id: $0.id, uri: $0.value) }
            let cfg = config(r[10])
            let writes = FirstRun.checkinWrites(plan, uris: uris, config: cfg).map { w -> JSONValue in
                .array([.string(w.op.rawValue), .string(w.planId), .string(w.id), X.text(w.name), .string(w.time), X.strings(w.trackers), X.int(w.added)])
            }
            try same(JSONValue.array(writes), r[11], "\(what) checkinWrites")
            try same(JSONValue.object(FirstRun.plannedCounts(plan, uris: uris, config: cfg).mapValues(JSONValue.int)), r[12], "\(what) plannedCounts")
        }
        for (i, row) in (root["starts"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let cfg = config(r[0])
            var devices: [String: CheckinDevice] = [:]
            for (id, value) in r[1].objectValue ?? [:] { devices[id] = CheckinDevice(json: value) }
            let s = FirstRun.startTimes(cfg, deviceFor: .map(devices))
            m.check(JSONValue.array([.bool(s.evening.on), .string(s.evening.time), .bool(s.morning.on), .string(s.morning.time)]), r[2], "startTimes #\(i)")
            let list = cfg?.raw["checkins"]?.arrayValue ?? []
            func index(_ c: CheckinDef?) -> JSONValue { c.map { c in X.int(list.firstIndex { $0.objectValue == c.raw }) } ?? .null }
            m.check(index(FirstRun.existingCheckin(cfg, "evening")), r[3], "existingCheckin evening #\(i)")
            m.check(index(FirstRun.existingCheckin(cfg, "morning")), r[4], "existingCheckin morning #\(i)")
            m.check(index(FirstRun.existingCheckin(cfg, "night")), r[5], "existingCheckin night #\(i)")
        }
        for (i, row) in (root["deviceTimes"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let write = r[0].arrayValue.map { w in
                CheckinWrite(op: w[0] == "create" ? .create : .update, time: w[1].stringValue ?? "")
            }
            let existing = r[1].objectValue.map(CheckinDef.init(raw:))
            let current = (r[2].arrayValue ?? []).compactMap(\.stringValue)
            let got = FirstRun.deviceTimesWrite(write, existing: existing, current: current).map(X.strings) ?? .null
            m.check(got, r[3], "deviceTimesWrite #\(i)")
        }
        let trackers = try (root["trackers"]?.arrayValue ?? []).map(X.tracker)
        for row in root["already"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let id = try #require(r[0].stringValue)
            let idea = try #require(index[id])
            let list = (r[1].arrayValue ?? []).compactMap(\.intValue).map { trackers[$0] }
            try same(X.text(FirstRun.alreadyTracking(idea, list)?.uri), r[2], "alreadyTracking \(idea.id)")
        }
        for row in root["visibility"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let id = try #require(r[0].stringValue)
            let idea = try #require(index[id])
            m.check(FirstRun.startVisibility(idea, nil).rawValue, r[1].stringValue ?? "", "startVisibility \(idea.id)")
            m.check(FirstRun.startVisibility(idea, .public).rawValue, r[2].stringValue ?? "", "startVisibility \(idea.id) public")
            m.check(FirstRun.startVisibility(idea, .unlisted).rawValue, r[3].stringValue ?? "", "startVisibility \(idea.id) unlisted")
        }
        let seedNow = try X.date(root["seedNow"])
        for (i, row) in (root["seeds"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let picked = try ideas(r[0])
            // A choice that is neither public nor unlisted leaves the account's default, as the JS's test does.
            let vis = pairs(r[1]).compactMap { p in TrackerVisibility(rawValue: p.value).map { (id: p.id, visibility: $0) } }
            let skip = (r[2].arrayValue ?? []).compactMap(\.stringValue)
            let items = FirstRun.seedItemsFor(picked, visibility: vis, skip: skip, now: seedNow, cal: Self.cal, newId: { "new" }).map { item -> JSONValue in
                .array([.string(item.id), .string(item.substrate.rawValue), .object(JSCataloguesFixture.withoutRowIds(item.fields))])
            }
            try same(JSONValue.array(items), r[3], "seedItemsFor #\(i)")
        }
        for row in root["words"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let n = r[0].intValue ?? 0
            m.check(FirstRun.numberWord(n), r[1].stringValue ?? "", "numberWord \(n)")
            m.check(FirstRun.pickedWords(n), r[2].stringValue ?? "", "pickedWords \(n)")
        }
        m.report("js-home-firstrun")
    }
}
