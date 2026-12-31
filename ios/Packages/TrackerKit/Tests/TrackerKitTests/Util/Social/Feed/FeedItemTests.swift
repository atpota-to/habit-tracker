// Feed items and their words (docs/ios/port/06-utils-social.md §5.7;
// scripts/check-social-models.mjs "feedItem", at 20:12 on Sunday 18 October
// 2026 in London, and scripts/check-friends.mjs "units", "private fields",
// "workouts" and "routes" at 20:20). Rows marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FeedItemTests {
    typealias B = FriendsBench
    static let DID = "did:plc:alex"
    static let MIRA = "did:plc:mira"
    static let NS = B.NS
    static let NOW = B.cal.make(2026, 9, 18, 20, 12)

    /// `new Date(2026, 9, day, hh, mm).toISOString()`.
    static func at(_ day: Int, _ hh: Int, _ mm: Int) -> String { ISOTime.string(B.cal.make(2026, 9, day, hh, mm)) }

    // MARK: The account

    static func tracker(_ kind: String, _ rkey: String, space: String? = nil, _ value: JSONObject) -> TrackerRef {
        B.record(kind, rkey, did: DID, space: space, ["visibility": "public"].merging(value) { $1 })
    }

    static func entry(_ t: TrackerRef, _ rkey: String, _ value: JSONObject) -> EntryRef {
        B.record("entry", rkey, did: DID, space: t.space,
                 ["tracker": .string(t.uri), "trackerKind": .string(t.substrate!.rawValue),
                  "visibility": t.value["visibility"]!].merging(value) { $1 })
    }

    static let run = tracker("number", "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
                                               "color": "brick"])
    static let water = tracker("number", "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses",
                                                   "scale": 0, "color": "slate"])
    static let stretch = tracker("number", "stretch", ["name": "Stretch", "inputMethod": "toggle", "scale": 0])
    static let mood = tracker("number", "mood", ["name": "Mood", "inputMethod": "rating", "scale": 0,
                                                 "rating": ["min": 1, "max": 5], "visibility": "unlisted"])
    static let read = tracker("time", "read", ["name": "Reading", "inputMethod": "clock",
                                               "categories": ["Papers", "Novel"], "color": "plum"])
    static let garden = tracker("list", "garden", ["name": "Garden log", "inputMethod": "note"])
    static let lifts = tracker("dataset", "lifts", [
        "name": "Lifts", "inputMethod": "form",
        "fields": [["key": "exercise", "label": "Exercise", "type": "text"],
                   ["key": "reps", "label": "Reps", "type": "number", "scale": 0]],
    ])
    static let shed = tracker("project", "shed", [
        "name": "Shed",
        "milestones": [["id": "m1", "title": "Pour the base", "done": true, "doneAt": .string(at(17, 15, 0)), "order": 0],
                       ["id": "m2", "title": "Walls", "order": 1]],
    ])
    static let secret = tracker("number", "secret", space: "at:space/\(DID)/\(NS).personal/self",
                                ["name": "Secret", "inputMethod": "value", "unit": "mg", "scale": 0])
    static let trackers = [run, water, stretch, mood, read, garden, lifts, shed, secret]

    static let entries: [String: [EntryRef]] = [
        run.uri: [
            entry(run, "r1", ["date": "2026-10-17", "value": 84, "createdAt": .string(at(17, 7, 40))]),
            entry(run, "r2", ["date": "2026-10-18", "value": 59, "createdAt": .string(at(18, 7, 40)), "note": "Canal loop"]),
            entry(run, "r3", ["date": "2026-10-16", "value": 50, "createdAt": .string(at(16, 7, 40)), "visibility": "unlisted"]),
            entry(run, "r4", ["date": "2026-10-10", "value": 30, "createdAt": .string(at(10, 7, 40)), "backfill": true]),
        ],
        water.uri: [entry(water, "w1", ["date": "2026-10-18", "value": 6, "createdAt": .string(at(18, 12, 0))])],
        stretch.uri: [
            entry(stretch, "s1", ["date": "2026-10-18", "value": 1, "createdAt": .string(at(18, 8, 0))]),
            entry(stretch, "s2", ["date": "2026-10-17", "value": 0, "createdAt": .string(at(17, 8, 0))]),
        ],
        mood.uri: [entry(mood, "m1", ["date": "2026-10-18", "value": 4, "createdAt": .string(at(18, 20, 0))])],
        read.uri: [
            entry(read, "t1", ["date": "2026-10-18", "value": 3960, "startedAt": .string(at(18, 18, 0)),
                               "endedAt": .string(at(18, 19, 6)), "choice": "Papers", "createdAt": .string(at(18, 19, 6))]),
            entry(read, "t2", ["date": "2026-10-17", "value": 2520, "startedAt": .string(at(17, 21, 0)),
                               "endedAt": .string(at(17, 21, 42)), "choice": "Novel", "createdAt": .string(at(17, 21, 42))]),
        ],
        garden.uri: [
            entry(garden, "g1", ["date": "2026-10-18", "value": 1, "title": "Beds", "note": "Canal loop, finally dry",
                                 "createdAt": .string(at(18, 16, 0))]),
            entry(garden, "g2", ["date": "2026-10-15", "value": 1, "note": "Mulched", "createdAt": .string(at(15, 16, 0))]),
            entry(garden, "g3", ["date": "2026-10-14", "value": 1, "createdAt": .string(at(14, 16, 0))]),
        ],
        lifts.uri: [
            entry(lifts, "l1", ["date": "2026-10-17", "fields": [["key": "exercise", "text": "Squat"], ["key": "reps", "value": 5]],
                                "note": "Felt good", "createdAt": .string(at(17, 18, 0))]),
        ],
        secret.uri: [entry(secret, "x1", ["date": "2026-10-18", "value": 3, "createdAt": .string(at(18, 9, 0))])],
    ]

    static func mine(all: Bool = true, from: String? = nil, to: String? = nil, _ list: [TrackerRef] = trackers,
                     totalOf: ((TrackerRef, [EntryRef], String, Date) -> String?)? = nil) -> [FeedItem] {
        FeedItem.mine(trackers: list, entriesByTracker: entries, did: DID, handle: "alex.test", from: from, to: to,
                      now: NOW, includeUnlisted: all, totalOf: totalOf)
    }

    static let byId = Dictionary(mine().map { ($0.rkey ?? $0.id, $0) }) { _, last in last }
    static func item(_ id: String) throws -> FeedItem { try #require(byId[id]) }
    static func milestone() throws -> FeedItem { try #require(mine().first { $0.type == .milestone }) }

    static func text(_ item: FeedItem?, _ viewer: UnitsViewer = B.metric) -> String {
        FeedWords.entryText(item, locale: B.us, viewer: viewer)
    }

    static func detail(_ item: FeedItem?, _ viewer: UnitsViewer = B.metric) -> String {
        FeedWords.detailText(item, locale: Units.enUS, viewer: viewer)
    }

    // MARK: What shows on your profile (D-38)

    @Test func aCheckinShowsOnlyWhileItsTrackerIsPublicToo() {
        func at(_ visibility: JSONValue?) -> TrackerRef {
            var run = Self.run
            run.value["visibility"] = visibility
            return run
        }
        let rows = ["public", "unlisted", nil, ""].enumerated().map { at, visibility -> EntryRef in
            var row = Self.entries[Self.run.uri]![1]
            row.uri += "v\(at)"
            row.rkey += "v\(at)"
            row.value["visibility"] = visibility.map(JSONValue.string)
            return row
        }
        func shows(_ tracker: TrackerRef?) -> [Bool] { rows.map { FeedItem.entryOnProfile(tracker, $0) } }
        #expect(shows(at("public")) == [true, false, true, true], "a public tracker: each entry says, else the tracker")
        #expect(shows(at("unlisted")) == [false, false, false, false], "off your profile: its old public ones go with it")
        #expect(shows(at(nil)) == [false, false, false, false], "no visibility saved reads as off your profile")
        #expect(shows(nil) == [false, false, false, false], "no tracker")
        var secret = Self.secret
        secret.value["visibility"] = "public"
        #expect(!FeedItem.entryOnProfile(secret, rows[0]), "in a space: never")
        // A finished step has no entry: its project says.
        #expect(FeedItem.entryOnProfile(at("public"), nil) && !FeedItem.entryOnProfile(at("unlisted"), nil))

        func mine(_ tracker: TrackerRef) -> Int {
            FeedItem.mine(trackers: [tracker], entriesByTracker: [tracker.uri: rows], did: Self.DID, now: Self.NOW).count
        }
        #expect(mine(at("public")) == 3 && mine(at("unlisted")) == 0, "your own items say the same")
    }

    // MARK: Readings

    @Test func entryText() throws {
        let rows = [("r2", "5.9 km"), ("w1", "6 glasses"), ("s1", "Done"), ("s2", "Not done"), ("t1", "1h 06m"), ("t2", "42m"),
                    ("g1", "Beds"), ("g2", "Mulched"), ("g3", "A note"), ("l1", "Squat")]
        for (id, words) in rows { #expect(Self.text(try Self.item(id)) == words, "\(id)") }
        #expect(Self.text(try Self.milestone()) == "Pour the base")
        for (result, words) in [("win", "Won"), ("loss", "Lost"), ("draw", "Drew"), ("odd", "odd"), ("", "A match")] {
            #expect(Self.text(FeedItem(id: "x", substrate: "game", result: result)) == words)
        }
        let row = FeedItem(id: "x", substrate: "dataset", fields: [FieldValue(raw: ["key": "reps", "value": 5])])
        #expect(Self.text(row) == "A row")
        #expect(Self.text(FeedItem(id: "x", type: .milestone)) == "Step done")
        #expect(Self.text(FeedItem(id: "x", substrate: "project")) == "A step")
        let long = Self.text(FeedItem(id: "x", substrate: "list", note: String(repeating: "x", count: 40)))
        #expect(long.utf16.count == 26 && long.hasSuffix("…"))
        #expect(Self.text(nil) == "")
    }

    @Test func detailText() throws {
        #expect(Self.detail(try Self.item("g1")) == "Beds · Canal loop, finally dry")
        #expect(Self.detail(try Self.item("l1")) == "Felt good · Squat · 5")
        #expect(Self.detail(try Self.item("t1")) == "Papers")
        #expect(Self.detail(try Self.item("r2")) == "Canal loop")
        #expect(Self.detail(nil) == "")
    }

    @Test func words() throws {
        #expect(FeedWords.who(FeedItem(id: "x", actorDid: Self.DID), myDid: Self.DID) == "you")
        #expect(FeedWords.who(FeedItem(id: "x", actorHandle: "mira.test"), myDid: nil) == "@mira.test")
        #expect(FeedWords.who(FeedItem(id: "x", actorName: "Mira"), myDid: nil) == "Mira")
        #expect(FeedWords.who(FeedItem(id: "x"), myDid: nil) == "someone")
        #expect(FeedWords.who(nil, myDid: nil) == "someone")
        #expect(FeedWords.who(FeedItem(id: "x", actorDid: "did:plc:preview7friend7mira"), myDid: "") == "did:plc:preview7fr…")
        #expect(FeedWords.track(try Self.item("t1")) == "Reading · Papers")
        #expect(FeedWords.track(try Self.item("g1")) == "Garden log")
        #expect(FeedWords.track(nil) == "a tracker")
        #expect(FeedWords.track(FeedItem(id: "x", name: "")) == "a tracker")
        #expect(FeedWords.engagementWord(FeedItem(id: "x", likeCount: 2, commentCount: 1)) == "2 likes · 1 reply")
        #expect(FeedWords.engagementWord(FeedItem(id: "x", likeCount: 1, commentCount: 3)) == "1 like · 3 replies")
        #expect(FeedWords.engagementWord(FeedItem(id: "x")) == "")
        for (id, text) in [("g1", true), ("l1", true), ("r2", false), ("t1", false)] {
            #expect(FeedWords.isTextPayload(try Self.item(id)) == text)
            #expect(FeedWords.isNotes(try Self.item(id)) == text)
        }
        #expect(FeedWords.isNotes(try Self.milestone()))
        #expect(FeedWords.isNotes(FeedItem(id: "x", substrate: "game")))
        #expect(FeedWords.words("  spaced \n out ") == "spaced out")
        #expect(FeedWords.words("Best in months: 23:58 for the 5k") == "Best in months: 23:58…")
    }

    // MARK: Your own items

    @Test func mineLeavesOut() {
        func keys(_ list: [FeedItem]) -> [String] { list.map { $0.rkey ?? $0.id } }
        let total = { (t: TrackerRef, e: [EntryRef], d: String, _: Date) -> String? in
            "\(e.count) for \(t.tracker.name) on \(d)"
        }
        let all = Self.mine(totalOf: total), pub = Self.mine(all: false, totalOf: total)
        #expect(!keys(all).contains("r4"))
        for id in ["r3", "m1", "x1"] { #expect(keys(all).contains(id) && !keys(pub).contains(id), "\(id)") }
        #expect(keys(pub) == keys(all).filter { !["r3", "m1", "x1"].contains($0) })
        #expect(pub.allSatisfy { $0.mine && $0.actorDid == Self.DID && $0.actorHandle == "alex.test" })
        #expect(pub.first { $0.rkey == "r2" }?.total == "4 for Run on 2026-10-18")
        #expect(Self.mine([Self.run]).allSatisfy { $0.total == "" })
        let day = keys(Self.mine(all: false, from: "2026-10-17", to: "2026-10-17"))
        #expect(day.count == 5 && day.allSatisfy { ["r1", "s2", "t2", "l1"].contains($0) || $0.contains("-ms-") })
    }

    @Test func mineKeepsTheRecords() throws {
        let r2 = try Self.item("r2")
        #expect(r2.uri == "at://\(Self.DID)/\(Self.NS).entry/r2" && r2.trackerUri == Self.run.uri)
        #expect(r2.id == "\(Self.run.uri)-r2" && r2.tracker == Self.run && r2.entry?.rkey == "r2")
        #expect(r2.color == "brick" && r2.fields == nil && r2.result == "")
        // A step has no entry: its `uri` is the project's.
        let step = try Self.milestone()
        #expect(step.uri == Self.shed.uri && step.trackerUri == Self.shed.uri && step.entry == nil && step.rkey == nil)
    }

    @Test func running() throws {
        let clock = RunningClock(trackerUri: Self.read.uri, startedAt: Self.at(18, 19, 30), category: "Novel")
        let live = try #require(FeedItem.running(clock, trackers: Self.trackers, now: Self.NOW, did: Self.DID, cal: B.cal))
        #expect(live.live && live.mine && live.value == 2520 && live.total == "42m today" && live.date == "2026-10-18")
        #expect(live.id == "\(Self.read.uri):live" && live.choice == "Novel" && live.actorDid == Self.DID)
        #expect(FeedItem.running(nil, trackers: Self.trackers, now: Self.NOW, cal: B.cal) == nil)
        let stray = RunningClock(trackerUri: "at://x/y/z", startedAt: Self.at(18, 19, 0), category: nil)
        #expect(FeedItem.running(stray, trackers: Self.trackers, now: Self.NOW, cal: B.cal) == nil)
    }

    // MARK: Records into items, and back

    static let miraEntry = B.record("entry", "3kabc", did: MIRA, [
        "tracker": .string("at://\(MIRA)/\(NS).number/run"), "trackerKind": "number", "date": "2026-10-18", "value": 84,
        "note": "Canal loop", "createdAt": .string(at(18, 20, 12)),
    ])

    static func miraItem() throws -> FeedItem {
        let track = TrackerValue(raw: ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "moss",
                                       "engagement": "followers"])
        let who = ActorSummary(did: MIRA, handle: "mira.test", displayName: "Mira Okafor", avatar: "https://x/a.jpg")
        return try #require(FeedItem.fromRecords(entryURI: miraEntry.uri, entry: miraEntry.entry, tracker: track, profile: who))
    }

    @Test func fromRecords() throws {
        let it = try Self.miraItem()
        #expect(it.actorDid == Self.MIRA && it.rkey == "3kabc" && it.id == Self.miraEntry.uri && it.uri == Self.miraEntry.uri)
        #expect(it.actorName == "Mira Okafor" && it.actorHandle == "mira.test" && it.actorAvatar == "https://x/a.jpg")
        #expect(it.name == "Run" && it.unit == "km" && it.scale == 1 && it.color == "moss")
        #expect(it.engagement == "followers" && it.inputMethod == "value" && it.type == .entry && it.substrate == "number")
        #expect(Self.text(it) == "8.4 km")
        let bare = try #require(FeedItem.fromRecords(entryURI: Self.miraEntry.uri, entry: Self.miraEntry.entry, tracker: nil,
                                                     profile: nil, did: "did:plc:other", rkey: "r"))
        #expect(bare.name == "a tracker" && bare.actorHandle == nil && bare.actorName == nil && bare.inputMethod == nil)
        #expect(bare.actorDid == "did:plc:other" && bare.rkey == "r")
        #expect(FeedItem.fromRecords(entryURI: "", entry: nil, tracker: nil, profile: nil) == nil)
    }

    @Test func entriesAndTrackers() throws {
        let second = FeedItem(id: "at://\(Self.MIRA)/\(Self.NS).entry/3kdef", uri: "at://\(Self.MIRA)/\(Self.NS).entry/3kdef",
                              date: "2026-10-17", createdAt: Self.at(17, 8, 0), value: 50)
        let back = FeedItem.entries(from: [try Self.miraItem(), second, FeedItem(id: "x", uri: "at://x/y/z")])
        #expect(Array(back.keys) == ["at://\(Self.MIRA)/\(Self.NS).number/run"])
        let list = try #require(back.values.first)
        #expect(list.map(\.rkey) == ["3kabc"])
        #expect(list[0].value == ["date": "2026-10-18", "value": 84, "createdAt": .string(Self.at(18, 20, 12)),
                                  "note": "Canal loop", "title": "", "choice": ""])

        let row = DiscoveryRow(uri: "at://a/b/c", did: "a", kind: "time", record: ["name": "R"])
        let t = try #require(FeedItem.tracker(fromRow: row))
        #expect(t.uri == "at://a/b/c" && t.substrate == .time && t.value == ["name": "R"])
        #expect(FeedItem.tracker(fromRow: nil) == nil)
        #expect(FeedItem.tracker(fromRow: DiscoveryRow(uri: "", did: "a")) == nil)
    }

    @Test func buildFeed() throws {
        let t = Self.run
        let list = [Self.entry(t, "a", ["date": "2026-10-17", "value": 1, "createdAt": "2026-10-17T07:40:00.000Z"]),
                    Self.entry(t, "b", ["date": "2026-10-18", "value": 2, "createdAt": "2026-10-18T07:40:00.000Z"]),
                    Self.entry(t, "c", ["date": "2026-10-18", "value": 3])]
        let days = FeedItem.buildFeed(trackers: [t], entriesByTracker: [t.uri: list])
        #expect(days.map(\.date) == ["2026-10-18", "2026-10-17"])
        // One with no stamp sorts by its day's noon.
        #expect(days[0].items.map(\.rkey) == ["c", "b"])
        #expect(days[0].items[0].createdAt == "2026-10-18T12:00:00")
        #expect(days[0].items.allSatisfy { $0.uri == t.uri && !$0.mine && $0.entry == nil })
        #expect(FeedItem.buildFeed(trackers: [], entriesByTracker: [t.uri: list]).isEmpty)
    }

    /// Days and times of every shape sort as `localeCompare` sorts them.
    @Test func order() throws {
        let stamps = ["2026-10-18", "2026-10-18T07:40:00", "2026-10-18T07:40:00Z", "2026-10-18T07:40:00.000Z",
                      "2026-10-18T07:40:00.120Z", "2026-10-18T07:39:59.999Z", "2026-10-18T07:40:00+01:00", "2026-10-18T07:40",
                      "2026-1-8", "2026-10-18t07:40:00", "2026-10-18 07:40:00", "2025-12-31T23:59:59Z", "today", "", "２０２６-10-18"]
        let list = stamps.enumerated().map { Self.entry(Self.run, "e\($0)", ["date": "2026-10-18", "createdAt": .string($1)]) }
        let days = FeedItem.buildFeed(trackers: [Self.run], entriesByTracker: [Self.run.uri: list])
        // An entry with no time takes its day's noon.
        let expected = stamps.map { $0.isEmpty ? "2026-10-18T12:00:00" : $0 }.stableSorted { jsLocaleCompare($0, $1) > 0 }
        #expect(try #require(days.first).items.map(\.createdAt) == expected)
        let dated = stamps.dropLast(2).enumerated().map { Self.entry(Self.run, "d\($0)", ["date": .string($1)]) }
        #expect(FeedItem.buildFeed(trackers: [Self.run], entriesByTracker: [Self.run.uri: dated]).map(\.date)
            == stamps.dropLast(2).map { $0 }.stableSorted { jsLocaleCompare($0, $1) > 0 })
    }

    // MARK: Decoding

    static func decode(_ json: String) throws -> FeedItem {
        try JSONDecoder().decode(FeedItem.self, from: Data(json.utf8))
    }

    /// A row off the AppView's cache or a snapshot reads as the web reads one:
    /// a missing key, a null and a wrong type are the default.
    @Test func aSparseRowTakesItsDefaults() throws {
        #expect(try Self.decode(#"{"id":"a"}"#) == FeedItem(id: "a"))
        #expect(try Self.decode(#"{"id":"a","type":"milestone"}"#).type == .milestone)
        #expect(try Self.decode(#"{"id":"a","type":"later"}"#).type == .entry)
        #expect(throws: DecodingError.self) { try Self.decode("{}") }
        let json = #"{"id":"x","value":null,"scale":2.0,"title":null,"name":null,"note":5,"likeCount":3,"type":"odd","live":null}"#
        #expect(try Self.decode(json) == FeedItem(id: "x", name: "Untitled", scale: 2, likeCount: 3))
    }

    @Test func figuresAreNumbers() throws {
        let row = try Self.decode(#"{"id":"a","value":"61","scale":"1","target":null}"#)
        #expect(row.value == 61 && row.scale == 1 && row.target == nil)
        #expect(try Self.decode(#"{"id":"a","value":"x"}"#).value == nil)
    }

    @Test func aRowComesBackWhole() throws {
        let sent = FeedItem(id: "at://x/e/1", uri: "at://x/e/1", trackerUri: "at://did:plc:them/app.ethogram.number/run",
                            actorName: "Mira", substrate: "number", inputMethod: "value", name: "Run", unit: "m", scale: 3,
                            goal: Goal(raw: ["type": "reach", "targetValue": 20_000_000]), dimension: "distance",
                            value: 6_100_000, note: "Along the canal", likeCount: 2, mine: true)
        for item in [sent, try Self.item("l1"), try Self.milestone(), try Self.miraItem()] {
            #expect(try JSONDecoder().decode(FeedItem.self, from: JSONEncoder().encode(item)) == item)
        }
    }

    /// 07's figures read the row through a holder of its own words.
    @Test func itsHolder() {
        let row = FeedItem(id: "a", trackerUri: "at://did:plc:them/app.ethogram.dataset/w", substrate: "dataset",
                           inputMethod: "form", fieldSchema: [FieldDef(raw: ["key": "distance", "type": "number"])],
                           entryMode: "workout", sport: "run")
        #expect(row.holderRecord.uri == row.trackerUri && row.holderRecord.collection == "")
        #expect(Workout.isWorkout(row.holderRecord))
        #expect(FeedItem(id: "b", tracker: Self.run).holderRecord == Self.run)
    }

    // MARK: Units

    @Test func measure() throws {
        let measured = B.record("number", "run", ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3,
                                                  "dimension": "distance", "unitOverride": "mi", "visibility": "public"])
        let entry = B.record("entry", "3kaaa", ["date": "2026-10-18", "value": 5_230_000, "tracker": .string(measured.uri),
                                                "trackerKind": "number", "createdAt": "2026-10-18T19:00:00"])
        func built(_ t: TrackerRef) throws -> [FeedItem] {
            [try #require(FeedItem.forEntry(t, entry)), try B.cold(entry, t),
             try #require(FeedItem.buildFeed(trackers: [t], entriesByTracker: [t.uri: [entry]]).first?.items.first),
             try #require(FeedItem.mine(trackers: [t], entriesByTracker: [t.uri: [entry]], did: B.ME, now: B.NOW).first)]
        }
        for item in try built(measured) { #expect(item.dimension == "distance" && item.unitOverride == "mi") }
        #expect(Self.text(try built(measured)[3]) == "3.25 mi")

        var plain = measured
        plain.value = ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "visibility": "public"]
        // A connected tracker never measures, even with a dimension left on it.
        var linked = measured
        linked.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        for t in [plain, linked] {
            for item in try built(t) { #expect(item.dimension == nil && item.unitOverride == nil) }
            let bare = FriendsFeed.decorateOwnItem(FeedItem(id: "y"), tracker: t.tracker)
            #expect(bare.dimension == nil && bare.unitOverride == nil)
        }
        let row = FeedItem(id: "x", uri: entry.uri, trackerUri: measured.uri, substrate: "number", inputMethod: "value",
                           unit: "m", scale: 3, value: 5_230_000)
        let own = FriendsFeed.decorateOwnItem(row, tracker: measured.tracker)
        #expect(own.dimension == "distance" && own.unitOverride == "mi")
        #expect(FeedItem.forEntry(nil, entry) == nil && FeedItem.forEntry(measured, nil) == nil)
    }

    @Test func readsInTheViewersUnits() {
        #expect(Self.text(B.miraRun, B.imperial) == "3.25 mi")
        #expect(Self.text(B.miraRun) == "5.23 km")
        let lift = B.row(20, B.mira, "Strength", "slate", substrate: "dataset", inputMethod: "form",
                         at: "2026-10-18T18:00:00", fields: B.LIFT_ROW, schema: B.LIFT)
        #expect(Self.detail(lift) == "Squat · 5 · 5 · 80.0 kg")
        #expect(Self.detail(lift, B.imperial) == "Squat · 5 · 5 · 176.4 lb")
    }

    // MARK: Private columns

    @Test func broadcastFields() throws {
        let schema = B.RIDE_COLS.map(JSONValue.object)
        let row: [JSONValue] = [["key": "route", "text": "Canal loop"], ["key": "distance", "value": 184],
                                ["key": "hr", "value": 152], ["key": "kcal", "value": 612]]
        #expect(FeedItem.broadcastItemFields(schema: schema, row) == Array(row.prefix(2)))
        let lift = B.LIFT_ROW.map(JSONValue.object)
        #expect(FeedItem.broadcastItemFields(schema: B.LIFT.map(JSONValue.object), lift) == lift)
        #expect(FeedItem.broadcastItemFields(schema: nil, lift) == lift)
        #expect(FeedItem.broadcastItemFields(schema: schema, nil) == nil)

        let cols: [JSONObject] = [["key": "note", "label": "How it felt", "type": "text", "visibility": "unlisted"]] + B.RIDE_COLS
        let fields: [JSONObject] = [["key": "note", "text": "Rough legs"]] + row.compactMap(\.objectValue)
        var item = B.row(21, B.mira, "Ride", substrate: "dataset", inputMethod: "form", at: "2026-10-18T19:00:00",
                         fields: fields, schema: cols)
        #expect(Self.text(item) == "Canal loop" && Self.detail(item) == "Canal loop · 184")
        // Your own item is read by its tracker's columns.
        let own = FeedItem(id: "x", substrate: "dataset", fields: fields.map(FieldValue.init(raw:)), tracker: B.ride(cols))
        #expect(Self.text(own) == "Canal loop")
        item.fieldSchema = nil
        #expect(Self.detail(item) == "Rough legs · Canal loop · 184 · 152 · 612")
    }

    /// Your own joined rows: the entry stays whole for Edit, and nothing
    /// private reaches what a card reads.
    @Test func joinedRows() throws {
        let ride = B.ride()
        let row = try B.rideRow("3kride00000a1", route: "Canal loop", distance: 184, hr: 152, kcal: 612)
        #expect((row.entry.fields ?? []).contains { $0.key == "hr" })
        for all in [false, true] {
            let it = try #require(FeedItem.mine(trackers: [ride], entriesByTracker: [ride.uri: [row]], did: B.ME, now: B.NOW,
                                                includeUnlisted: all).first)
            #expect(it.fields?.map(\.key) == ["route", "distance"] && it.entry == row)
            let back = try TrackerJSON.encode(.object(try #require(FeedItem.entries(from: [it])[ride.uri]?.first?.value)))
            let text = String(decoding: back, as: UTF8.self)
            #expect(!text.contains("152") && !text.contains("612"))
        }
        // An entry off your profile stays out of the feed; on your own page it
        // still leaves its columns off your profile out.
        let off = try B.rideRow("3kride00000a2", route: "Hill reps", distance: 92, hr: 158, kcal: 655, visibility: "unlisted")
        #expect(FeedItem.mine(trackers: [ride], entriesByTracker: [ride.uri: [off]], did: B.ME, now: B.NOW).isEmpty)
        let own = FeedItem.mine(trackers: [ride], entriesByTracker: [ride.uri: [off]], did: B.ME, now: B.NOW, includeUnlisted: true)
        #expect(own.first?.fields?.map(\.key) == ["route", "distance"])
    }

    /// Heart rate was private when the row was written and is public now: its
    /// part's value still isn't printed. One written public, private now, drops.
    @Test func columnsThatMoved() throws {
        let columns = B.RIDE_COLS.map { column in
            var column = column
            if column["key"] == "hr" { column["visibility"] = nil }
            return column
        }
        let flipped = B.ride(columns)
        let row = try B.rideRow("3kride00000b1", route: "Canal loop", distance: 184, hr: 149, tracker: flipped)
        let it = try #require(FeedItem.mine(trackers: [flipped], entriesByTracker: [flipped.uri: [row]], did: B.ME, now: B.NOW).first)
        #expect(it.fields?.map(\.key) == ["route", "distance"])
        let old = try B.rideRow("3kride00000b2", route: "Old loop", distance: 120, hr: 151, kcal: 640, inPart: false)
        #expect(old.part == nil)
        let ride = B.ride()
        let mine = FeedItem.mine(trackers: [ride], entriesByTracker: [ride.uri: [old]], did: B.ME, now: B.NOW)
        #expect(mine.first?.fields?.map(\.key) == ["route", "distance"])
        #expect(try B.cold(old, ride).fields?.map(\.key) == ["route", "distance"])
    }

    // MARK: Workouts

    @Test func workoutKeys() throws {
        let run = try B.workout(B.mira.did, "run", "Running")
        let it = try B.cold(B.workoutRow(run, "3kwrun0000001"), run)
        #expect(it.entryMode == "workout" && it.sport == "run")
        #expect(Self.text(it) == "10.2 km · 52:10 · 5:07 /km" && Self.detail(it) == "10.2 km · 52:10 · 5:07 /km")
        var bare = run
        bare.value["sport"] = nil
        let second = try B.cold(B.workoutRow(bare, "3kwrun0000002"), bare)
        #expect(second.entryMode == "workout" && second.sport == nil)
        // Nothing else carries either key.
        let strength = try B.preview.tracker("Strength")
        var generic = strength
        generic.value["entryMode"] = "generic"
        let row = try #require(try B.preview.entries("Strength").first)
        for t in [strength, generic, B.ride()] {
            let plain = try B.cold(row, t)
            #expect(plain.entryMode == nil && plain.sport == nil)
        }
    }

    @Test func workoutWithNothingPublic() throws {
        let hidden = try B.workout(B.mira.did, "run", "Running", ["distance": "private", "moving": "unlisted", "hr": "unlisted"])
        let it = try B.cold(B.workoutRow(hidden, "3kwrun0000003"), hidden)
        #expect(Self.text(it) == "A run" && Self.detail(it) == "A run")
        // Node: a swim with every column private, and a sport the app doesn't know.
        var swim = try B.workout(B.mira.did, "swim", "Pool swims")
        swim.value["fields"] = B.fields((swim.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
            .map { $0.merging(["visibility": "private"]) { $1 } })
        var item = try B.cold(B.workoutRow(swim, "3kwswim000001", [["key": "distance", "value": 1_500_000]]), swim)
        #expect(Self.text(item) == "A swim" && item.fields == [])
        item.note = "Lanes"
        #expect(Self.detail(item) == "Lanes · A swim")
        var kayak = try B.workout(B.mira.did, "run", "Kayak")
        kayak.value["sport"] = "kayak"
        kayak.value["fields"] = []
        #expect(Self.text(try B.cold(B.workoutRow(kayak, "3kwkayak00001", []), kayak)) == "A workout")
    }

    // MARK: Routes

    @Test func coldRoute() throws {
        let pub = try B.workout(B.mira.did, "run", "Running", routes: "public")
        let row = B.workoutRow(pub, "3kwrr00000001", route: B.PUBLIC_ROUTE)
        #expect(try B.cold(row, pub).route == B.PUBLIC_ROUTE.polyline)
        var form = pub
        form.value["entryMode"] = "generic"
        let off = [try B.workout(B.mira.did, "run", "Running"), try B.workout(B.mira.did, "run", "Running", routes: "private"), form]
        for t in off { #expect(try B.cold(row, t).route == nil) }
        #expect(try B.cold(B.workoutRow(pub, "3kwrr00000002", route: B.PRIVATE_ROUTE), pub).route == nil)
        #expect(try B.cold(row, nil).route == nil)
        let spaced = B.record("entry", "3kwrr00000001", did: B.mira.did, space: B.PERSONAL, row.value)
        #expect(try B.cold(spaced, pub).route == nil)
        let bare = B.workoutRow(pub, "3kwrr00000003")
        #expect(try B.cold(bare, pub) == B.cold(bare, B.workout(B.mira.did, "run", "Running")))
    }

    @Test func ownRoute() throws {
        func mine(_ t: TrackerRef, _ row: EntryRef, all: Bool) -> [FeedItem] {
            FeedItem.mine(trackers: [t], entriesByTracker: [t.uri: [row]], did: B.ME, now: B.NOW, includeUnlisted: all)
        }
        let pub = try B.workout(B.ME, "run", "Running", routes: "public")
        let row = B.workoutRow(pub, "3kwrr00000010", route: B.PUBLIC_ROUTE)
        for all in [false, true] {
            #expect(mine(pub, row, all: all).first?.route == B.PUBLIC_ROUTE.polyline)
            // Private or off since: the old public one draws no more.
            for routes in ["private", nil] {
                let item = try #require(mine(try B.workout(B.ME, "run", "Running", routes: routes), row, all: all).first)
                #expect(item.route == nil)
            }
            // A part's route never leaves it, whatever the tracker says now.
            for routes in ["private", "public"] {
                let t = try B.workout(B.ME, "run", "Running", routes: routes)
                let joined = try B.joined(B.workoutRow(t, "3kwrr00000011"), t, fields: [], route: B.PRIVATE_ROUTE)
                #expect(joined.part?.value["route"]?.objectValue?["polyline"]?.stringValue == B.PRIVATE_ROUTE.polyline)
                #expect(try #require(mine(t, joined, all: all).first).route == nil)
            }
        }
        let spaced = B.record("dataset", "run", space: B.PERSONAL, pub.value)
        let hidden = B.record("entry", "3kwrr00000012", space: B.PERSONAL, row.value)
        #expect(mine(spaced, hidden, all: false).isEmpty)
        #expect(try #require(mine(spaced, hidden, all: true).first).route == nil)
        let preview = B.preview
        #expect(FeedItem.mine(trackers: preview.trackers, entriesByTracker: preview.entries, did: B.ME, now: B.NOW,
                              includeUnlisted: true).allSatisfy { $0.route == nil && $0.dimension == nil })
    }
}
