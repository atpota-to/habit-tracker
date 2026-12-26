// Sharing in the store (docs/ios/port/02-store.md §1.7, §1.17, §2.12, §2.22,
// vectors §5.15): the ledger (`src/state/shareStore.js`: the cadence count,
// the first post's latch and the milestones'), then what a log posts, when,
// and what never is.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SharingStoreTests {
    static let did = "did:plc:me"
    static let run = "at://did:plc:me/to.atpota.tracker.number/run"
    static let swim = "at://did:plc:me/to.atpota.tracker.number/swim"

    let kv = MemoryKeyValueStore()

    private func stored() throws -> JSONValue {
        try TrackerJSON.decode(Data(try #require(kv.string(forKey: "tracker-share-did:plc:me")).utf8))
    }

    /// The counts and fires of `n` logs at `every`.
    private func bumps(_ n: Int, every: Double) -> [String] {
        let ledger = ShareLedger(kv: MemoryKeyValueStore())
        return (0 ..< n).map { _ in
            let r = ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run, every: every)
            return "\(r.count) \(r.fire)"
        }
    }

    @Test func cadence() {
        #expect(bumps(4, every: 3) == ["1 false", "2 false", "3 true", "4 false"])
        #expect(bumps(3, every: 0) == ["1 true", "2 true", "3 true"])
        #expect(bumps(4, every: 2.9) == ["1 false", "2 true", "3 false", "4 true"])
        // Node: anything under 1 or not a number is every log; Infinity never.
        for every in [1, 0.5, -3, -.infinity, .nan] { #expect(bumps(2, every: every) == ["1 true", "2 true"], "\(every)") }
        #expect(bumps(2, every: .infinity) == ["1 false", "2 false"])
        let ledger = ShareLedger(kv: kv)
        #expect(ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run).fire, "every log by default")
    }

    @Test func nothingWithoutAnAccountOrATracker() {
        let ledger = ShareLedger(kv: kv)
        for (did, uri) in [("", Self.run), (Self.did, "")] {
            let r = ledger.bumpAndShouldShare(did: did, trackerUri: uri, every: 1)
            #expect(r.count == 0 && !r.fire)
            ledger.markSharedBefore(did: did, trackerUri: uri)
            ledger.markMilestone(did: did, trackerUri: uri, event: "goal")
        }
        #expect(kv.keys.isEmpty)
    }

    @Test func latches() throws {
        let ledger = ShareLedger(kv: kv)
        #expect(!ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        ledger.markSharedBefore(did: Self.did, trackerUri: Self.run)
        #expect(ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        #expect(!ledger.hasSharedBefore(did: Self.did, trackerUri: Self.swim))
        #expect(!ledger.hasSharedBefore(did: "did:plc:b", trackerUri: Self.run), "accounts never share a ledger")

        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "goal"))
        ledger.markMilestone(did: Self.did, trackerUri: Self.run, event: "goal")
        ledger.markMilestone(did: Self.did, trackerUri: Self.run, event: "streak-30")
        #expect(ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "goal"))
        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "streak-7"))
        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.swim, event: "goal"))
        _ = ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.swim, every: 3)

        // The web's JSON, byte for byte but for the maps' order.
        #expect(try stored() == [
            "counts": [Self.swim: 1],
            "posted": [Self.run: true],
            "milestones": ["\(Self.run)::goal": true, "\(Self.run)::streak-30": true],
        ])
        // A new launch reads it back.
        let next = ShareLedger(kv: kv)
        #expect(next.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        #expect(next.bumpAndShouldShare(did: Self.did, trackerUri: Self.swim, every: 2).count == 2)
    }

    /// The web's own ledger, one from before milestones, and ones that don't
    /// read.
    @Test func whatIsStored() throws {
        let ledger = ShareLedger(kv: kv)
        kv.setString(#"{"counts":{"\#(Self.run)":4},"posted":{"\#(Self.run)":true},"later":7}"#, forKey: ShareLedger.key(did: Self.did))
        #expect(ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run))
        #expect(!ledger.hasFiredMilestone(did: Self.did, trackerUri: Self.run, event: "goal"))
        #expect(ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run, every: 5) == (5, true))
        #expect(try stored().objectValue?["later"] == 7, "a key it doesn't know is kept")
        for junk in ["", "{", "null", "[]", "7", #"{"counts":3}"#] {
            kv.setString(junk, forKey: ShareLedger.key(did: Self.did))
            #expect(!ledger.hasSharedBefore(did: Self.did, trackerUri: Self.run), "\(junk)")
            #expect(ledger.bumpAndShouldShare(did: Self.did, trackerUri: Self.run, every: 2) == (1, false), "\(junk)")
            #expect(try stored() == ["counts": [Self.run: 1], "posted": [:]], "\(junk)")
        }
    }

    /// The posts that are due, as the web's ledger has them.
    @Test func waiting() throws {
        typealias Waiting = ShareLedger.Waiting
        let ledger = ShareLedger(kv: kv)
        #expect(ledger.waiting(did: Self.did).isEmpty)
        let log = Waiting(uri: Self.run, event: "log:e2", entry: "e2", day: "2026-10-18", post: "3kb")
        let goal = Waiting(uri: Self.run, event: "goal", entry: "e1", day: "2026-10-18", post: "3ka")
        let step = Waiting(uri: Self.swim, event: "log:m1", step: "m1", day: "2026-10-18", post: "3kc")
        for share in [log, goal, step] { ledger.hold(share, did: Self.did) }
        #expect(ledger.waiting(did: Self.did) == [goal, log, step], "the first due first")
        #expect(try stored().objectValue?["waiting"]?.objectValue?["\(Self.run)::goal"]
            == ["uri": .string(Self.run), "event": "goal", "entry": "e1", "day": "2026-10-18", "post": "3ka"])
        #expect(goal.isMilestone && !log.isMilestone && !step.isMilestone)

        // Due again, it keeps the key it was tried with.
        ledger.hold(Waiting(uri: Self.run, event: "goal", entry: "e9", day: "2026-10-20", post: "3kz"), did: Self.did)
        #expect(ShareLedger(kv: kv).waiting(did: Self.did).first
            == Waiting(uri: Self.run, event: "goal", entry: "e9", day: "2026-10-20", post: "3ka"))
        for share in [goal, step] { ledger.drop(share, did: Self.did) }
        #expect(ledger.waiting(did: Self.did) == [log])
        ledger.hold(log, did: "")
        #expect(ledger.waiting(did: "").isEmpty)

        for junk in [#"{"waiting":7}"#, #"{"waiting":{"a":null,"b":{"uri":"x"},"c":[1]}}"#] {
            kv.setString(junk, forKey: ShareLedger.key(did: Self.did))
            #expect(ledger.waiting(did: Self.did).isEmpty, "\(junk)")
        }
    }

    // MARK: Posting as you log

    typealias V = StoreVectors

    /// What the store asked of the composer.
    @MainActor private final class Composer {
        private(set) var asked: [SharePayload] = []
        var messages: [String] { asked.map(\.message) }

        init(_ world: StoreWorld) {
            world.compose.setHandler { [weak self] in self?.asked.append($0) }
        }
    }

    /// An account whose composer is open, with one tracker that shares.
    private func sharing(_ share: JSONObject, _ value: JSONObject = [:], as substrate: Substrate = .number, rkey: String = "run",
                         in space: String? = nil, now: String = "2026-10-18T19:20:00.000Z", on device: StoreWorld.Device? = nil)
        async -> (world: StoreWorld, composer: Composer, tracker: RepoRecord) {
        let world = StoreWorld(on: device, now: now, locale: "en_US")
        let composer = Composer(world)
        await world.signIn()
        var record: JSONObject = ["name": "Run", "inputMethod": "value", "scale": 0, "share": .object(share),
                                  "createdAt": .string(now)]
        for (key, field) in value { record[key] = field }
        let tracker = V.row(substrate.rawValue, rkey, space: space, record)
        world.store.trackers = [tracker]
        return (world, composer, tracker)
    }

    private func ledger(_ world: StoreWorld) -> JSONObject {
        world.device.kv.string(forKey: ShareLedger.key(did: V.me)).map(V.object) ?? [:]
    }

    /// The milestones latched for a tracker, by name.
    private func latched(_ world: StoreWorld, _ tracker: RepoRecord) -> [String] {
        (ledger(world)["milestones"]?.objectValue ?? [:]).keys.compactMap { key in
            key.hasPrefix(tracker.uri + "::") ? String(key.dropFirst(tracker.uri.count + 2)) : nil
        }.sorted()
    }

    /// Every third new day: the first time offered, then posted.
    @Test func everyThird() async throws {
        let (world, composer, run) = await sharing(["enabled": true, "every": 3])
        for day in 11 ... 13 { #expect(world.store.logNumber(run, value: 5, date: "2026-10-\(day)").ok) }
        await world.settle()
        let first = try #require(composer.asked.first)
        #expect(composer.asked.count == 1 && first.kind == .log && first.firstRun == true && first.trackerUri == run.uri)
        #expect(first.subject == nil && first.visibility == nil && first.message == "Logged Run: 5")
        let card = "kind=log&title=Run&handle=me.test&subtitle=Public+accountability+in+the+Atmosphere&value=5"
        #expect(first.link == "https://app.test/s?\(card)&to=%2F&ref=me.test" && first.embed?.uri == first.link)
        #expect(first.ogImageUrl == "https://app.test/api/og?\(card)")
        #expect(world.services.posts.isEmpty && world.messages.isEmpty)

        // A day logged again or taken back is no new one.
        world.store.logNumber(run, value: 6, date: "2026-10-13")
        world.store.logNumber(run, value: 1, op: .add, date: "2026-10-13")
        #expect(ledger(world)["counts"]?.objectValue?[run.uri] == 3)

        world.store.markTrackerShared(run.uri)
        for day in 14 ... 15 { world.store.logNumber(run, value: 5, date: "2026-10-\(day)") }
        await world.settle()
        #expect(world.services.posts.isEmpty)
        world.store.logNumber(run, value: 8, date: "2026-10-16", note: "Windy")
        await world.settle()
        #expect(composer.asked.count == 1 && world.messages == ["Shared to Bluesky"])
        #expect(world.toasts.toasts[0].kind == .success)
        world.timers.advance(ms: 2499)
        #expect(world.messages == ["Shared to Bluesky"])
        world.timers.advance(ms: 1)
        #expect(world.messages.isEmpty, "up for 2.5 seconds")
        let post = try #require(world.services.posts.first)
        #expect(post.message == "Logged Run: 8" && post.ogImageUrl?.query()?.hasSuffix("&value=8") == true)
        #expect(post.embed?["external"]?.objectValue?["description"] == "8 · Check in once or twice a day. Track anything.")
        #expect(world.host.records(did: V.me, collection: PostService.collection).map(\.value["text"]) == [.string(post.message)])
    }

    /// Nothing is even counted while sharing is off, for every tracker or this
    /// one, nor for what never posts.
    @Test func neverPosted() async {
        let every: JSONObject = ["enabled": true, "every": 1]
        let connection: JSONValue = ["collection": "app.bsky.feed.post"]
        for (name, share, value, space) in [
            ("off", ["enabled": false, "every": 1], [:], nil),
            ("no settings", [:], [:], nil),
            ("in the personal space", every, [:], V.personal),
            ("in a group's", every, [:], V.group),
            ("an unknown trigger", ["enabled": true, "trigger": "weekly"], [:], nil),
        ] as [(String, JSONObject, JSONObject, String?)] {
            let (world, composer, run) = await sharing(share, value, in: space)
            #expect(world.store.logNumber(run, value: 5).ok, "\(name)")
            await world.settle()
            #expect(composer.asked.isEmpty && world.services.posts.isEmpty && ledger(world).isEmpty, "\(name)")
        }
        // Connected and archived ones refuse the log; asked anyway, nothing.
        for (name, value) in [("connected", ["connection": connection]), ("archived", ["archivedAt": "2026-10-01T12:00:00.000Z"])]
            as [(String, JSONObject)] {
            let (world, composer, run) = await sharing(every, value)
            #expect(!world.store.logNumber(run, value: 5).ok, "\(name)")
            world.store.maybeAutoShare(run, entry: deterministicEntryRkey(trackerUri: run.uri, date: "2026-10-18"))
            #expect(composer.asked.isEmpty && ledger(world).isEmpty, "\(name)")
        }
        // Paused for the account, then on again.
        let (world, composer, run) = await sharing(every)
        #expect(world.store.isAutoShareEnabled)
        await world.store.setAutoShareEnabled(false)
        world.store.logNumber(run, value: 5)
        #expect(!world.store.isAutoShareEnabled && composer.asked.isEmpty && ledger(world).isEmpty)
        await world.store.setAutoShareEnabled(true)
        world.store.logNumber(run, value: 5, date: "2026-10-17")
        #expect(world.store.isAutoShareEnabled && composer.asked.count == 1)
    }

    /// Only what beats every day before it, and never the first.
    @Test func aRecord() async {
        let (world, composer, run) = await sharing(["enabled": true, "trigger": "record"], ["goal": ["type": "reach", "targetValue": 20,
                                                                                                    "aggregation": "sum", "period": "week"]])
        for (day, value) in [("10", 5), ("11", 5), ("12", 4)] { world.store.logNumber(run, value: value, date: "2026-10-\(day)") }
        #expect(composer.asked.isEmpty)
        world.store.logNumber(run, value: 6, date: "2026-10-13")
        #expect(composer.messages == ["New best on Run: 6."])
        // Raised later the same day: that day was shared already.
        world.store.logNumber(run, value: 9, date: "2026-10-13")
        #expect(composer.asked.count == 1 && latched(world, run).isEmpty)
        world.store.logNumber(run, value: 10, date: "2026-10-14")
        #expect(composer.messages == ["New best on Run: 6.", "New best on Run: 10."])
    }

    /// The day's first tap only, whatever it climbs to.
    @Test func aCounter() async {
        let (world, composer, water) = await sharing(["enabled": true, "every": 1], ["inputMethod": "counter", "name": "Water"])
        for _ in 0 ..< 4 { #expect(world.store.stepCounter(water, delta: 1).ok) }
        #expect(composer.messages == ["Logged Water: 1"] && ledger(world)["counts"]?.objectValue?[water.uri] == 1)
    }

    // MARK: A goal met (P9.3)

    private static let december = "2026-12-17T12:00:00.000Z"
    private static let onGoal: JSONObject = ["enabled": true, "trigger": "goal"]

    /// A tracker summing to a goal of 3.
    private func goal(_ name: String, _ more: JSONObject, target: Int = 3) -> JSONObject {
        ["name": .string(name), "goal": .object(["type": "reach", "aggregation": "sum", "targetValue": .int(target)].merging(more) { _, new in new })]
    }

    /// A goal counting from its start can be shared again once it starts
    /// again.
    @Test func aGoalFromAStart() async throws {
        let (world, composer, pages) = await sharing(Self.onGoal, goal(
            "Pages", ["countFrom": "start", "startDate": "2026-12-01T12:00:00.000Z"]), rkey: "pages", now: Self.december)
        func log(_ date: String, _ value: Int) async {
            world.store.logNumber(pages, value: value, date: date)
            await world.settle()
        }
        await log("2026-11-20", 5)
        await log("2026-12-02", 1)
        #expect(composer.asked.isEmpty && latched(world, pages).isEmpty)
        await log("2026-12-03", 2)
        #expect(composer.messages == ["Hit my goal on Pages since Dec 1: 3 of 3."] && composer.asked[0].firstRun == true)
        #expect(latched(world, pages) == ["goal:2026-12-01"])
        world.store.markTrackerShared(pages.uri)
        await log("2026-12-04", 1)
        #expect(composer.asked.count == 1 && world.services.posts.isEmpty)

        let again = goal("Pages", ["countFrom": "start", "startDate": "2026-12-05T12:00:00.000Z"])["goal"] ?? .null
        world.store.updateTracker(pages, ["goal": .set(again)])
        await world.settle()
        await log("2026-12-06", 1)
        #expect(latched(world, pages) == ["goal:2026-12-01"] && world.services.posts.isEmpty)
        await log("2026-12-07", 2)
        #expect(world.services.posts.map(\.message) == ["Hit my goal on Pages since Dec 5: 3 of 3."])
        #expect(world.messages == ["Shared to Bluesky"] && latched(world, pages) == ["goal:2026-12-01", "goal:2026-12-05"])
        await log("2026-12-08", 1)
        #expect(composer.asked.count == 1 && world.services.posts.count == 1)
        #expect(latched(world, pages) == ["goal:2026-12-01", "goal:2026-12-05"])
    }

    /// One counting everything has one latch, whatever start its finish gives
    /// it.
    @Test func aGoalCountingEverything() async {
        let (world, composer, steps) = await sharing(Self.onGoal, goal(
            "Steps", ["startDate": "2026-12-01T12:00:00.000Z", "deadline": "2026-12-31T12:00:00.000Z"]), rkey: "steps", now: Self.december)
        world.store.logNumber(steps, value: 5, date: "2026-11-20")
        #expect(composer.messages == ["Hit my goal on Steps: 5 of 3."] && latched(world, steps) == ["goal"])
        let moved = goal("Steps", ["startDate": "2026-12-05T12:00:00.000Z", "deadline": "2026-12-31T12:00:00.000Z"])["goal"] ?? .null
        world.store.updateTracker(steps, ["goal": .set(moved)])
        world.store.logNumber(steps, value: 1, date: "2026-12-06")
        await world.settle()
        #expect(composer.asked.count == 1 && latched(world, steps) == ["goal"])
    }

    /// Counting from a start it doesn't name: the day it was made.
    @Test func aGoalFromTheDayItWasMade() async {
        let (world, composer, laps) = await sharing(Self.onGoal, goal("Laps", ["countFrom": "start"]), rkey: "laps", now: Self.december)
        world.store.logNumber(laps, value: 5, date: "2026-12-16")
        #expect(composer.asked.isEmpty && latched(world, laps).isEmpty)
        world.store.logNumber(laps, value: 3, date: "2026-12-17")
        #expect(composer.messages == ["Hit my goal on Laps since Dec 17: 3 of 3."] && latched(world, laps) == ["goal"])
    }

    /// A form's goal on a private column, or on one off the profile, is met by
    /// what only its owner reads: nothing is posted, nor latched, so it still
    /// can be once the column is public (`goalOnBroadcast`).
    @Test(arguments: [("private", 0), ("unlisted", 0), (nil, 1)] as [(String?, Int)])
    func aGoalOnAColumnOthersDontSee(_ visibility: String?, asked: Int) async {
        let (world, composer, ride) = await sharing(Self.onGoal, PartsWorld.form(
            "Ride", [("km", "Distance", nil), ("hr", "Heart rate", visibility)],
            ["goal": ["type": "reach", "basis": "field", "key": "hr", "aggregation": "max", "targetValue": 150, "countFrom": "start",
                      "startDate": "2026-12-01T12:00:00.000Z"]]), as: .dataset, rkey: "ride", now: Self.december)
        let row = V.row("entry", "r1", ["tracker": .string(ride.uri), "trackerKind": "dataset", "date": "2026-12-16",
                                        "fields": PartsWorld.json([("km", 10), ("hr", 190)]), "createdAt": "2026-12-16T08:00:00.000Z"])
        world.store.entriesByTracker = [ride.uri: [row]]
        world.store.maybeAutoShare(ride, entry: "r1")
        #expect(composer.asked.count == asked && latched(world, ride).count == asked, "\(composer.messages)")
    }

    @Test func aGoalOfTime() async {
        let (world, composer, practice) = await sharing(Self.onGoal, goal(
            "Practice", ["countFrom": "start", "startDate": "2026-12-03T12:00:00.000Z"], target: 3600), as: .time, rkey: "practice", now: Self.december)
        for (day, minutes, asked) in [("02", 50, 0), ("03", 30, 0), ("04", 40, 1)] {
            #expect(world.store.addTimeEntry(practice, startedAt: "2026-12-\(day)T09:00:00.000Z",
                                             endedAt: "2026-12-\(day)T09:\(minutes):00.000Z").ok)
            #expect(composer.asked.count == asked, "\(day) December")
        }
        #expect(composer.messages == ["Hit my goal on Practice."] && latched(world, practice) == ["goal:2026-12-03"])
    }

    /// Each length once. Its words name the days only when the goal is one.
    @Test(arguments: [(nil, "Kept my streak going on Run."), (["type": "streak", "cadence": ["type": "daily"]], "7-day streak on Run.")]
        as [(JSONValue?, String)])
    func aStreak(_ goal: JSONValue?, _ words: String) async {
        let (world, composer, run) = await sharing(["enabled": true, "trigger": "streak"],
                                                   ["inputMethod": "toggle"].merging(goal.map { ["goal": $0] } ?? [:]) { _, new in new })
        for day in 11 ... 16 { world.store.logNumber(run, value: 1, date: "2026-10-\(day)") }
        #expect(composer.asked.isEmpty, "6 days, and not up to today")
        world.store.logNumber(run, value: 1, date: "2026-10-17")
        #expect(composer.messages == [words] && latched(world, run) == ["streak-7"])
        world.store.logNumber(run, value: 1, date: "2026-10-18")
        #expect(composer.asked.count == 1 && latched(world, run) == ["streak-7"])
    }

    // MARK: The other ways to log

    /// Each new session, note, row and match over is one; none of their edits
    /// is.
    @Test func everyKindOfLog() async throws {
        let every: JSONObject = ["enabled": true, "every": 1]
        let start = "2026-10-18T08:00:00.000Z", end = "2026-10-18T08:30:00.000Z"

        let (time, timeAsked, practice) = await sharing(every, ["name": "Practice"], as: .time)
        time.store.addTimeEntry(practice, startedAt: start, endedAt: end, note: "  Scales ")
        #expect(timeAsked.messages == ["30m of Practice today"])
        time.store.editTimeEntry(practice, entry: time.store.entries(for: practice.uri)[0], note: "Chords")
        #expect(timeAsked.asked.count == 1)
        // A clock stopped is a session like any other.
        time.store.startClock(practice)
        time.clock.advance(seconds: 600)
        #expect(time.store.stopClock()?.ok == true && timeAsked.asked.count == 2)

        let (list, listAsked, garden) = await sharing(every, ["name": "Garden", "inputMethod": "note"], as: .list)
        list.store.addListEntry(garden, text: " Planted garlic ")
        #expect(listAsked.messages == ["New entry in Garden: “Planted garlic”"])
        let entry = list.store.entries(for: garden.uri)[0]
        list.store.editListEntry(garden, entry: entry, text: "Planted onions")
        list.store.deleteListEntry(garden, entry: entry)
        list.store.restoreEntry(garden, entry: entry)
        #expect(listAsked.asked.count == 1 && ledger(list)["counts"]?.objectValue?[garden.uri] == 1)

        let (rows, rowsAsked, lifts) = await sharing(
            every, ["name": "Lifts", "inputMethod": "form", "fields": [["key": "reps", "label": "Reps", "type": "number"]]], as: .dataset)
        rows.store.addRow(lifts, fields: [FieldValue(raw: ["key": "reps", "value": 5])], note: "Heavy")
        #expect(rowsAsked.messages == ["Logged Lifts"])
        rows.store.editRow(lifts, entry: rows.store.entries(for: lifts.uri)[0], note: "Light")
        #expect(rowsAsked.asked.count == 1)

        let (games, gamesAsked, darts) = await sharing(
            every, ["name": "Darts", "inputMethod": "scorecard", "format": "solo",
                    "roundFields": [["key": "pts", "label": "Points", "type": "number"]]], as: .game)
        games.store.startGameSession(darts)
        let match = try #require(games.store.entries(for: darts.uri).first)
        #expect(gamesAsked.asked.isEmpty, "a match begun is nothing to share yet")
        #expect(games.store.endGameSession(darts, session: match).ok && gamesAsked.asked.count == 1)
        #expect(games.store.logGameSession(darts, rounds: []).ok && gamesAsked.messages.count == 2 && gamesAsked.messages[1] == "Logged Darts")
    }

    // MARK: A project's steps

    @Test func aStepTicked() async {
        let steps: JSONValue = .array((1 ... 3).map { .object(["id": .string("m\($0)"), "title": .string("Step \($0)"), "order": .int($0)]) })
        let (world, composer, move) = await sharing(["enabled": true, "every": 2], ["name": "Move house", "milestones": steps],
                                                    as: .project, rkey: "move")
        #expect(world.store.toggleMilestone(move, id: "m1").ok && composer.asked.isEmpty)
        world.store.toggleMilestone(move, id: "m1")
        world.store.toggleMilestone(move, id: "nope")
        #expect(ledger(world)["counts"]?.objectValue?[move.uri] == 1, "unticking counts for nothing")
        world.store.toggleMilestone(move, id: "m2")
        #expect(composer.messages == ["Milestone done on Move house (33% complete)."])
        #expect(composer.asked[0].firstRun == true && composer.asked[0].trackerUri == move.uri)

        // Told once, when the last is done.
        let (done, doneAsked, trip) = await sharing(Self.onGoal, ["name": "", "milestones": steps], as: .project, rkey: "trip")
        done.store.markTrackerShared(trip.uri)
        for id in ["m1", "m2"] { done.store.toggleMilestone(trip, id: id) }
        await done.settle()
        #expect(done.services.posts.isEmpty && latched(done, trip).isEmpty)
        for _ in 0 ..< 3 { done.store.toggleMilestone(trip, id: "m3") }
        await done.settle()
        #expect(done.services.posts.map(\.message) == ["Hit my goal on My project: 100% complete."] && doneAsked.asked.isEmpty)
        #expect(latched(done, trip) == ["goal"] && done.messages == ["Shared to Bluesky"])

        // Never one in a space.
        let (space, spaceAsked, secret) = await sharing(["enabled": true], ["milestones": steps], as: .project, in: V.personal)
        #expect(space.store.toggleMilestone(secret, id: "m1").ok && spaceAsked.asked.isEmpty && ledger(space).isEmpty)
    }

    // MARK: Posting

    /// An account whose tracker has had its first post, so the rest go by
    /// themselves, and is on its host too.
    private func posting(_ share: JSONObject, _ value: JSONObject = [:], as substrate: Substrate = .number)
        async -> (world: StoreWorld, composer: Composer, tracker: RepoRecord) {
        let made = await sharing(share, value, as: substrate)
        made.world.host.put(made.tracker.value, did: V.me, collection: made.tracker.collection, rkey: made.tracker.rkey)
        made.world.store.markTrackerShared(made.tracker.uri)
        return made
    }

    private func go(_ online: Bool, _ world: StoreWorld) async {
        world.network.isOnline = online
        world.sync.set(online: online)
        world.store.connectivityChanged(online: online)
        await world.settle()
    }

    /// What is on the host.
    private func posted(_ world: StoreWorld) -> [String] {
        world.host.records(did: V.me, collection: PostService.collection).compactMap { $0.value["text"]?.stringValue }.sorted()
    }

    private static let toThree: JSONObject = ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 3]]

    /// A post that fails for want of an answer says nothing, stays due, and
    /// goes at the next chance under the same key, once.
    @Test func aPostThatFails() async {
        let (world, composer, run) = await posting(["enabled": true, "every": 1])
        world.services.fail { $0.collection == PostService.collection ? StoreWorld.error(502) : nil }
        #expect(world.store.logNumber(run, value: 5).ok)
        await world.settle()
        #expect(world.services.posts.count == 1 && world.messages.isEmpty && composer.asked.isEmpty && posted(world).isEmpty)
        #expect(!world.store.entries(for: run.uri).isEmpty && !world.queued.contains { $0.collection == PostService.collection })
        world.services.answer()
        await world.store.refresh()
        await world.settle()
        #expect(posted(world) == ["Logged Run: 5"] && world.messages == ["Shared to Bluesky"])
        #expect(Set(world.services.posts.map(\.rkey)).count == 1 && world.services.posts[0].rkey != nil)
        await world.store.refresh()
        await world.settle()
        #expect(world.services.posts.count == 2 && world.shares.waiting(did: V.me).isEmpty)
    }

    /// A milestone reached offline counts as shared only once its post is up.
    @Test func aGoalMetOffline() async {
        let (world, _, run) = await posting(Self.onGoal, Self.toThree)
        await go(false, world)
        world.store.logNumber(run, value: 3)
        await world.settle()
        #expect(world.services.posts.isEmpty && latched(world, run).isEmpty)
        await go(true, world)
        #expect(posted(world) == ["Hit my goal on Run: 3 of 3."] && latched(world, run) == ["goal"])
        world.store.logNumber(run, value: 1, date: "2026-10-17")
        await go(true, world)
        #expect(world.services.posts.count == 1)
    }

    /// The app closed before it could go: the next launch sends it. So does
    /// the next log.
    @Test func aLaunchOrALogLater() async {
        let device = StoreWorld.Device()
        let (first, _, run) = await sharing(Self.onGoal, Self.toThree, on: device)
        first.host.put(run.value, did: V.me, collection: run.collection, rkey: run.rkey)
        first.store.markTrackerShared(run.uri)
        await go(false, first)
        first.store.logNumber(run, value: 3)
        await first.settle()
        first.store.persist()
        first.snapshots.persistNow()
        let next = StoreWorld(on: device, services: first.services, locale: "en_US", launch: 1)
        await next.signIn()
        #expect(posted(next) == ["Hit my goal on Run: 3 of 3."] && latched(next, run) == ["goal"])

        let (world, _, swim) = await posting(Self.onGoal, Self.toThree)
        world.services.fail { $0.collection == PostService.collection ? StoreWorld.error(503) : nil }
        world.store.logNumber(swim, value: 3)
        await world.settle()
        world.services.answer()
        world.store.logNumber(swim, value: 1, date: "2026-10-17")
        await world.settle()
        #expect(posted(world) == ["Hit my goal on Run: 4 of 3."])
    }

    /// The host took it and the answer never came: asked again, it is the same
    /// post.
    @Test func anAnswerLost() async {
        let (world, _, run) = await posting(Self.onGoal, Self.toThree)
        // The next post waits, lands, and says it didn't.
        let gate = world.services.hold { $0.collection == PostService.collection }
        world.store.logNumber(run, value: 3)
        await world.settle()
        guard let post = world.services.posts.first else { return #expect(Bool(false), "nothing was sent") }
        _ = try? await world.host.sendComposedPost(did: V.me, post: post)
        gate.open(StoreWorld.error(nil))
        await world.settle()
        #expect(world.messages.isEmpty && latched(world, run).isEmpty)
        await world.store.refresh()
        await world.settle()
        #expect(posted(world).count == 1 && world.services.posts.count == 2 && latched(world, run) == ["goal"])
    }

    /// Its words are about its own day: after it a log's post is let go, and a
    /// milestone waits for the next log that finds it met.
    @Test func theDayAfter() async {
        let (world, _, run) = await posting(Self.onGoal, Self.toThree)
        await go(false, world)
        world.store.logNumber(run, value: 3)
        world.clock.advance(seconds: 86400)
        await go(true, world)
        #expect(world.services.posts.isEmpty && latched(world, run).isEmpty)
        world.store.logNumber(run, value: 1)
        await world.settle()
        #expect(posted(world) == ["Hit my goal on Run: 4 of 3."] && latched(world, run) == ["goal"])

        let (other, _, swim) = await posting(["enabled": true, "every": 1])
        await go(false, other)
        other.store.logNumber(swim, value: 3)
        other.clock.advance(seconds: 86400)
        await go(true, other)
        #expect(other.services.posts.isEmpty && other.shares.waiting(did: V.me).isEmpty)
    }

    /// What it says isn't so any more, or it may no longer be said.
    @Test(arguments: ["cleared", "off", "all off", "archived", "deleted"])
    func undoneBeforeItGoes(_ how: String) async {
        let (world, _, run) = await posting(Self.onGoal, Self.toThree)
        await go(false, world)
        let store = world.store
        store.logNumber(run, value: 3)
        switch how {
        case "cleared": store.clearDay(run)
        case "off": store.saveShareConfig(run, ShareConfig(raw: ["enabled": false, "trigger": "goal"]))
        case "all off": await store.setAutoShareEnabled(false)
        case "archived": store.toggleArchive(run)
        default: await store.deleteTracker(run)
        }
        await go(true, world)
        #expect(world.services.posts.isEmpty && latched(world, run).isEmpty)
    }

    /// Each log's post waits, with its words as they are when it goes; the
    /// same words aren't posted twice, and it is said once.
    @Test func severalWaiting() async throws {
        let (world, _, garden) = await posting(["enabled": true, "every": 1], ["name": "Garden", "inputMethod": "note"], as: .list)
        await go(false, world)
        for line in ["Garlic", "Leeks", "Kale"] { world.store.addListEntry(garden, text: line) }
        let rows = world.store.entries(for: garden.uri)
        world.store.editListEntry(garden, entry: try #require(rows.first { $0.value["note"] == "Leeks" }), text: "Onions")
        world.store.deleteListEntry(garden, entry: try #require(rows.first { $0.value["note"] == "Kale" }))
        await go(true, world)
        #expect(posted(world) == ["New entry in Garden: “Garlic”", "New entry in Garden: “Onions”"])
        #expect(world.messages == ["Shared to Bluesky"])

        let (time, _, focus) = await posting(["enabled": true, "every": 1], ["name": "Focus"], as: .time)
        await go(false, time)
        for hour in ["08", "09"] {
            time.store.addTimeEntry(focus, startedAt: "2026-10-18T\(hour):00:00.000Z", endedAt: "2026-10-18T\(hour):30:00.000Z")
        }
        await go(true, time)
        #expect(posted(time) == ["1h of Focus today"] && time.shares.waiting(did: V.me).isEmpty)
    }

    /// A best and a step wait the same way, and go only while they still are.
    @Test func aBestAndAStepWaiting() async {
        let (world, _, run) = await posting(["enabled": true, "trigger": "record"])
        world.store.logNumber(run, value: 5, date: "2026-10-16")
        await go(false, world)
        world.store.logNumber(run, value: 9)
        world.store.logNumber(run, value: 7, date: "2026-10-17")
        await go(true, world)
        #expect(posted(world) == ["New best on Run: 9."])

        let steps: JSONValue = .array((1 ... 2).map { .object(["id": .string("m\($0)"), "title": .string("Step \($0)"), "order": .int($0)]) })
        let (shed, _, project) = await posting(["enabled": true, "every": 1], ["name": "Shed", "milestones": steps], as: .project)
        await go(false, shed)
        for id in ["m1", "m2", "m2"] { shed.store.toggleMilestone(project, id: id) }
        await go(true, shed)
        #expect(posted(shed) == ["Milestone done on Shed (50% complete)."] && shed.shares.waiting(did: V.me).isEmpty)
    }

    /// One the host turns down says so, once, and isn't tried again.
    @Test func aPostRefused() async {
        for (name, words) in [("Run", "Couldn’t share Run to Bluesky."), ("", "Couldn’t share your log to Bluesky.")] {
            let (world, _, run) = await posting(Self.onGoal, Self.toThree.merging(["name": .string(name)]) { _, new in new })
            world.services.fail { $0.collection == PostService.collection ? StoreWorld.error(400) : nil }
            world.store.logNumber(run, value: 3)
            await world.settle()
            #expect(world.messages == [words] && world.toasts.toasts[0].kind == .error)
            world.services.answer()
            world.store.logNumber(run, value: 1, date: "2026-10-17")
            await world.store.refresh()
            await world.settle()
            #expect(world.services.posts.count == 1 && latched(world, run) == ["goal"])
        }
    }

    /// Another account isn't told about the last one's post.
    @Test func aPostAndAnotherAccount() async {
        let (world, _, run) = await sharing(["enabled": true, "every": 1])
        world.store.markTrackerShared(run.uri)
        let gate = world.services.hold { $0.collection == PostService.collection }
        world.store.logNumber(run, value: 5)
        await world.settle()
        #expect(gate.isWaiting)
        await world.signIn("did:plc:alex")
        gate.open()
        await world.settle()
        #expect(world.toasts.toasts.isEmpty && world.services.posts.count == 1)
        #expect(world.shares.waiting(did: V.me).count == 1, "still its own to finish")
    }

    /// With no web address there is nowhere for a link to lead (C-35).
    @Test func noWebAddress() async {
        let world = StoreWorld(webApp: nil), composer = Composer(world)
        await world.signIn()
        let run = V.row("number", "run", ["name": "Run", "inputMethod": "value", "share": ["enabled": true, "every": 1]])
        world.store.trackers = [run]
        #expect(world.store.logNumber(run, value: 5).ok && composer.asked.isEmpty && ledger(world).isEmpty)
    }

    // MARK: The settings

    /// The composer's words for a draft, whether or not anything is saved.
    @Test func aPreview() async throws {
        let (world, composer, run) = await sharing(["enabled": false, "message": "Saved words"], ["visibility": "public"])
        world.store.logNumber(run, value: 5)
        world.store.previewTrackerShare(run, share: ShareConfig(raw: ["enabled": true, "message": "Come along"]), visibility: .unlisted)
        let draft = try #require(composer.asked.first)
        #expect(draft.kind == .log && draft.subject == run.uri && draft.trackerUri == run.uri && draft.visibility == "unlisted")
        #expect(draft.firstRun == nil && draft.message == "Come along\nLogged Run: 5")
        // A word that is no visibility says nothing.
        world.store.previewTrackerShare(run, visibility: TrackerVisibility(rawValue: "friends"))
        #expect(composer.asked.last?.visibility == nil && composer.asked.last?.message == "Saved words\nLogged Run: 5")
        #expect(ledger(world).isEmpty, "it counts toward nothing")
    }

    @Test func theSettings() async {
        let (world, _, run) = await sharing([:], ["share": .null])
        let store = world.store
        func held() -> JSONValue? { store.currentTracker(run.uri)?.value["share"] }
        store.saveShareConfig(run, ShareConfig(raw: ["enabled": true, "every": 3, "later": 7]))
        #expect(held() == ["enabled": true, "every": 3, "later": 7])
        store.saveShareConfig(run, ShareConfig(raw: ["enabled": false, "every": 3, "message": "Hi"]))
        #expect(held() == ["enabled": false, "every": 3, "message": "Hi"])
        store.saveShareConfig(run, ShareConfig(raw: ["every": 3]))
        #expect(held() == ["enabled": false, "every": 3])
        store.saveShareConfig(run, nil)
        #expect(held() == ["enabled": false])
        await store.setHaptics(false)
        #expect(store.preferences?.value["haptics"] == false)
        await store.setHaptics(true)
        #expect(store.preferences?.value["haptics"] == true)
    }
}
