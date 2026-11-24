import Foundation
import Testing
@testable import TrackerKit

/// The entry writers over a fake network (02 §5.16 #1-6 and #9-11, the
/// entry rows of §5.25 and check-shell's signed-out cases for them, 01
/// correction 10, 00 §3.17's `date:` and `at:`), and `GameScoring`'s cases
/// (00 §4.6 gives it no suite of its own). The rig starts at
/// 2026-10-18T19:20:00.000Z (20:20 in London, BST), with the TIDs
/// `3kentrytid001`, `3kentrytid002`, … for the entries it makes. The steps
/// beside the JS are in `EntryWriterTests+JS.swift`.
@MainActor @Suite struct EntryWriterTests {
    static let me = StoreRig.me
    static let personal = "at://\(me)/space/\(trackerNS).personal/self"
    static let tids = (1...12).map { "3kentrytid" + String(repeating: "0", count: 3 - String($0).count) + String($0) }
    static let entryNS = TrackerCollection.entry.nsid
    static let now = "2026-10-18T19:20:00.000Z"
    static let today = "2026-10-18"
    static let yesterday = "2026-10-17"

    /// A tracker, public or in `space`.
    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject = [:], space: String? = nil) -> TrackerRef {
        let collection = substrate.collection.nsid
        var record: JSONObject = ["$type": .string(collection), "name": .string(rkey), "createdAt": "2026-10-01T08:00:00.000Z"]
        for (key, item) in value { record[key] = item }
        let uri = space.flatMap { SpaceURI.buildRecord(spaceUri: $0, authorDid: me, collection: collection, rkey: rkey) }
            ?? buildAtUri(did: me, collection: collection, rkey: rkey)
        return RepoRecord(uri: uri, rkey: rkey, cid: "bafy\(rkey)", collection: collection, space: space, value: record)
    }

    /// An entry of `tracker` as the PDS holds it.
    static func entry(_ tracker: TrackerRef, _ rkey: String, _ value: JSONObject) -> EntryRef {
        var record: JSONObject = ["$type": .string(entryNS), "tracker": .string(tracker.uri),
                                  "trackerKind": .string(tracker.substrate?.rawValue ?? ""), "visibility": "unlisted"]
        for (key, item) in value { record[key] = item }
        return RepoRecord(uri: buildAtUri(did: me, collection: entryNS, rkey: rkey), rkey: rkey, cid: "bafy\(rkey)", collection: entryNS,
                          value: record)
    }

    /// The day's own key of a number tracker's entry.
    static func dayKey(_ tracker: TrackerRef, _ date: String = today) -> String {
        deterministicEntryRkey(trackerUri: tracker.uri, date: date)
    }

    static func opKey(_ rkey: String, space: String? = nil) -> String {
        OutboxOp.key(did: me, collection: entryNS, rkey: rkey, space: space)
    }

    /// A rig signed in, its PDS holding `pds`, the load waited for.
    static func rig(_ pds: [RepoRecord] = []) async throws -> StoreRig {
        let rig = try StoreRig(tids: tids)
        rig.services.preview.seed(pds, did: me)
        await rig.signIn()
        return rig
    }

    static let run = tracker(.number, "3kruntrack22", ["inputMethod": "value", "unit": "km", "scale": 1])
    static let water = tracker(.number, "3kwatertrk22", ["inputMethod": "counter"])
    static let stretch = tracker(.number, "3kstretchk22", ["inputMethod": "toggle"])
    static let garden = tracker(.list, "3kgardenlst2", ["inputMethod": "note", "visibility": "public"])
    static let lift = tracker(.dataset, "3kliftdata22", ["inputMethod": "form", "fields": [["key": "reps", "label": "Reps", "type": "number"]]])
    static let darts = tracker(.game, "3kdartsgam22", ["inputMethod": "scorecard", "format": "versus",
                                                      "roundFields": [["key": "score", "label": "Score", "type": "number"]],
                                                      "scoring": ["key": "score", "aggregation": "sum", "direction": "high"]])

    /// A dataset row's cells, as `FieldValue`s (00 C-7).
    static func cells(_ items: [JSONObject]) -> [FieldValue] {
        items.map(FieldValue.init(raw:))
    }

    /// A game round, as a `GameRound` (00 C-7).
    static func played(_ raw: JSONObject) -> GameRound {
        GameRound(raw: raw)
    }

    // MARK: 02 §5.16 #1, a number day

    /// `logNumber(run, 5)` on 2026-10-18 makes the day's entry at its own
    /// key and one put; `op: .add` adds to it under the same op; `clearDay`
    /// takes it out and the op becomes a delete.
    @Test func aNumberDayIsUpsertedAddedToAndCleared() async throws {
        let rig = try await Self.rig([Self.run])
        let store = rig.store
        let rkey = Self.dayKey(Self.run)
        #expect(store.logNumber(Self.run, value: 5) == OkResult(ok: true))
        let record: JSONObject = ["$type": .string(Self.entryNS), "tracker": .string(Self.run.uri), "trackerKind": "number",
                                  "date": "2026-10-18", "value": 5, "visibility": "unlisted", "createdAt": .string(Self.now)]
        let row = try #require(store.entriesByTracker[Self.run.uri]?.first)
        #expect(row.rkey == rkey && row.value == record && row.uri == buildAtUri(did: Self.me, collection: Self.entryNS, rkey: rkey))
        #expect(rig.queued() == [Self.opKey(rkey)])
        #expect(rig.outbox.op(forKey: Self.opKey(rkey))?.record == record)

        #expect(store.logNumber(Self.run, value: 3, op: .add) == OkResult(ok: true))
        #expect(store.entriesByTracker[Self.run.uri]?.map(\.value["value"]) == [8])
        #expect(rig.queued() == [Self.opKey(rkey)] && rig.outbox.op(forKey: Self.opKey(rkey))?.record?["value"] == 8)

        store.clearDay(Self.run)
        #expect(store.entriesByTracker[Self.run.uri] == [])
        #expect(rig.queued() == [Self.opKey(rkey)] && rig.outbox.op(forKey: Self.opKey(rkey))?.type == .delete)
        #expect(rig.toasts.toasts.isEmpty && rig.haptics.fired.isEmpty)
    }

    /// Logging a day again stamps a fresh `createdAt` (the counter keeps the
    /// first; 02 §2.9), a note is written as it is, and an empty one not.
    @Test func aRelogStampsAFreshCreatedAt() async throws {
        let rig = try await Self.rig([Self.run])
        rig.store.logNumber(Self.run, value: 5, note: " felt good ")
        rig.clock.advance(by: 60)
        rig.store.logNumber(Self.run, value: 6, note: "")
        let value = try #require(rig.store.entriesByTracker[Self.run.uri]?.first?.value)
        #expect(value["createdAt"] == "2026-10-18T19:21:00.000Z" && value["note"] == nil && value["value"] == 6)
        rig.store.logNumber(Self.run, value: 7, note: " felt good ")
        #expect(rig.store.entriesByTracker[Self.run.uri]?.first?.value["note"] == " felt good ")
    }

    // MARK: 02 §5.16 #2-4, refusals

    /// `entry: { max: 10 }`, scale 0, unit km: 11 is refused with the
    /// guardrail's words, and nothing is written. An `.add` is held to the
    /// bound on the day's final value.
    @Test func theGuardrailRefusesAValueOverTheCap() async throws {
        let capped = Self.tracker(.number, "3kcappedtr22", ["inputMethod": "value", "unit": "km", "scale": 0, "entry": ["max": 10]])
        let rig = try await Self.rig([capped])
        let words = "Over the daily cap of 10 km"
        #expect(rig.store.logNumber(capped, value: 11) == OkResult(ok: false, refusal: .guardrail(words)))
        #expect(rig.toastLines == [words] && rig.toasts.toasts.first?.kind == .info)
        #expect(rig.store.entriesByTracker[capped.uri] == nil && rig.outbox.count(for: Self.me) == 0)
        #expect(rig.store.logNumber(capped, value: 6) == OkResult(ok: true))
        #expect(rig.store.logNumber(capped, value: 5, op: .add) == OkResult(ok: false, refusal: .guardrail(words)))
        #expect(rig.store.entriesByTracker[capped.uri]?.first?.value["value"] == 6)
        #expect(rig.store.editDay(capped, date: Self.today, value: 12) == OkResult(ok: false, refusal: .guardrail(words)))
    }

    /// An archived tracker refuses a new datapoint with its toast; its day
    /// can still be edited and cleared (02 §2.25 #4).
    @Test func anArchivedTrackerRefusesANewDatapoint() async throws {
        let old = Self.tracker(.number, "3koldtrack22", ["inputMethod": "counter", "archivedAt": "2026-10-10T08:00:00.000Z"])
        let rig = try await Self.rig([old, Self.entry(old, Self.dayKey(old), ["date": .string(Self.today), "value": 2])])
        let words = "This tracker is archived. Unarchive it to log."
        #expect(rig.store.logNumber(old, value: 1) == OkResult(ok: false, refusal: .archived))
        #expect(rig.store.stepCounter(old) == CounterResult(ok: false))
        #expect(rig.toastLines == [words, words] && rig.haptics.fired.isEmpty)
        #expect(rig.outbox.count(for: Self.me) == 0)
        #expect(rig.store.editDay(old, date: Self.today, value: 3) == OkResult(ok: true))
        rig.store.clearDay(old)
        #expect(rig.store.entriesByTracker[old.uri] == [] && rig.outbox.op(forKey: Self.opKey(Self.dayKey(old)))?.type == .delete)
    }

    /// A connected tracker fills itself in: a log, an edit, a counter's tap
    /// are refused with the toast; a clear does nothing and says nothing.
    @Test func aConnectedTrackerRefusesHandLogging() async throws {
        let steps = Self.tracker(.number, "3kstepstrk22", ["inputMethod": "value", "connection": ["collection": "app.bsky.feed.post", "metric": "count"]])
        let rig = try await Self.rig([steps, Self.entry(steps, Self.dayKey(steps), ["date": .string(Self.today), "value": 4])])
        let words = "It logs itself from another app, so there’s nothing to log by hand."
        #expect(rig.store.logNumber(steps, value: 1) == OkResult(ok: false, refusal: .connected))
        #expect(rig.toastLines == [words])
        rig.store.clearDay(steps)
        #expect(rig.toastLines == [words] && rig.store.entriesByTracker[steps.uri]?.count == 1)
        #expect(rig.store.editDay(steps, date: Self.today, value: 2) == OkResult(ok: false, refusal: .connected))
        #expect(rig.store.stepCounter(steps) == CounterResult(ok: false))
        #expect(rig.toastLines == [words, words, words] && rig.haptics.fired.isEmpty)
        #expect(rig.outbox.count(for: Self.me) == 0)
    }

    /// A tracker that is not a number tracker refuses the day writers
    /// without a word.
    @Test func otherSubstratesRefuseTheDayWritersSilently() async throws {
        let rig = try await Self.rig([Self.garden])
        #expect(rig.store.logNumber(Self.garden, value: 1) == OkResult(ok: false))
        #expect(rig.store.editDay(Self.garden, date: Self.today, value: 1) == OkResult(ok: false))
        #expect(rig.store.stepCounter(Self.garden) == CounterResult(ok: false))
        rig.store.clearDay(Self.garden)
        #expect(rig.toasts.toasts.isEmpty && rig.outbox.count(for: Self.me) == 0 && rig.store.entriesByTracker[Self.garden.uri] == nil)
    }

    // MARK: 02 §5.16 #5, the counter

    /// Base 3: ten taps of +1 come to 13 in state and in exactly one op,
    /// the day's `createdAt` the first write's; a tap of -20 is held at 0.
    @Test func tenCounterTapsComeToOneOp() async throws {
        let base = Self.entry(Self.water, Self.dayKey(Self.water), ["date": .string(Self.today), "value": 3,
                                                                   "createdAt": "2026-10-18T08:00:00.000Z"])
        let rig = try await Self.rig([Self.water, base])
        for tap in 1...10 {
            #expect(rig.store.stepCounter(Self.water) == CounterResult(ok: true, value: 3 + tap))
            rig.clock.advance(by: 1)
        }
        let key = Self.opKey(Self.dayKey(Self.water))
        #expect(rig.queued() == [key] && rig.outbox.op(forKey: key)?.record?["value"] == 13)
        #expect(rig.store.entriesByTracker[Self.water.uri]?.map(\.value["value"]) == [13])
        #expect(rig.store.stepCounter(Self.water, delta: -20) == CounterResult(ok: true, value: 0))
        let value = try #require(rig.store.entriesByTracker[Self.water.uri]?.first?.value)
        #expect(value["value"] == 0 && value["createdAt"] == "2026-10-18T08:00:00.000Z")
        #expect(rig.haptics.fired == Array(repeating: .light, count: 11))
        #expect(rig.queued() == [key] && rig.outbox.op(forKey: key)?.record == value)
    }

    /// With no entry the first tap stamps the day's `createdAt` and later
    /// taps keep it; after a clear the next tap starts from 0. The counter
    /// reads its visibility from the store's copy of the tracker (02 §2.25
    /// #5), and saturates at `Int`'s ends.
    @Test func aCounterDayKeepsItsFirstCreatedAt() async throws {
        let rig = try await Self.rig([Self.water])
        rig.store.stepCounter(Self.water, delta: 2)
        rig.clock.advance(by: 30)
        var passed = Self.water
        passed.value["visibility"] = "public"
        rig.store.stepCounter(passed, delta: 1, note: "two")
        var value = try #require(rig.store.entriesByTracker[Self.water.uri]?.first?.value)
        #expect(value["value"] == 3 && value["createdAt"] == .string(Self.now) && value["visibility"] == "unlisted" && value["note"] == "two")
        rig.store.clearDay(Self.water)
        #expect(rig.store.stepCounter(Self.water) == CounterResult(ok: true, value: 1))
        value = try #require(rig.store.entriesByTracker[Self.water.uri]?.first?.value)
        #expect(value["createdAt"] == "2026-10-18T19:20:30.000Z")
        #expect(rig.store.stepCounter(Self.water, delta: .max) == CounterResult(ok: true, value: .max))
        #expect(rig.store.stepCounter(Self.water, delta: 1) == CounterResult(ok: true, value: .max))
        #expect(rig.store.stepCounter(Self.water, delta: .min) == CounterResult(ok: true, value: 0))
    }

    // MARK: 02 §5.16 #6, the toggle

    /// No entry today: a tap logs 1 with a medium haptic; a second clears
    /// the day with a light one.
    @Test func aToggleIsDoneThenUndone() async throws {
        let rig = try await Self.rig([Self.stretch])
        let store = rig.store
        #expect(store.tapToggle(Self.stretch, entries: store.entriesByTracker[Self.stretch.uri] ?? []) == OkResult(ok: true))
        #expect(store.entriesByTracker[Self.stretch.uri]?.map(\.value["value"]) == [1])
        #expect(rig.haptics.fired == [.medium])
        #expect(store.tapToggle(Self.stretch, entries: store.entriesByTracker[Self.stretch.uri] ?? []) == nil)
        #expect(store.entriesByTracker[Self.stretch.uri] == [])
        #expect(rig.haptics.fired == [.medium, .light])
        #expect(rig.outbox.op(forKey: Self.opKey(Self.dayKey(Self.stretch)))?.type == .delete)
    }

    /// The haptic comes first, so a tap on an archived toggle still gives
    /// one before the refusal's toast.
    @Test func aToggleTapGivesItsHapticBeforeARefusal() async throws {
        let old = Self.tracker(.number, "3koldtoggl22", ["inputMethod": "toggle", "archivedAt": "2026-10-10T08:00:00.000Z"])
        let rig = try await Self.rig([old])
        #expect(rig.store.tapToggle(old, entries: []) == OkResult(ok: false, refusal: .archived))
        #expect(rig.haptics.fired == [.medium] && rig.toastLines == ["This tracker is archived. Unarchive it to log."])
    }

    /// 00 §3.17: a replayed tap carries its moment (`at`), which picks the
    /// day and stamps the entry; `date` toggles that day, read from that
    /// day's value; `untapToggle(date:)` clears that day.
    @Test func aReplayedToggleKeepsItsMomentAndDay() async throws {
        let rig = try await Self.rig([Self.stretch, Self.entry(Self.stretch, Self.dayKey(Self.stretch, Self.yesterday),
                                                               ["date": .string(Self.yesterday), "value": 1])])
        let store = rig.store
        rig.clock.advance(by: 6 * 3600)  // 02:20 on the 19th in London
        let tapped = try #require(JSDate.parse("2026-10-18T21:00:00.000Z", cal: rig.clock.cal))
        #expect(store.tapToggle(Self.stretch, entries: store.entriesByTracker[Self.stretch.uri] ?? [], at: tapped) == OkResult(ok: true))
        let made = try #require(store.entriesByTracker[Self.stretch.uri]?.last)
        #expect(made.rkey == Self.dayKey(Self.stretch) && made.value["date"] == .string(Self.today)
            && made.value["createdAt"] == "2026-10-18T21:00:00.000Z")
        // Yesterday is done: a tap on it clears it.
        #expect(store.tapToggle(Self.stretch, entries: store.entriesByTracker[Self.stretch.uri] ?? [], date: Self.yesterday) == nil)
        #expect(store.entriesByTracker[Self.stretch.uri]?.map(\.value["date"]) == [.string(Self.today)])
        #expect(rig.haptics.fired == [.medium, .light])
        store.untapToggle(Self.stretch, entries: [], date: Self.today)
        #expect(store.entriesByTracker[Self.stretch.uri] == [])
        #expect(rig.outbox.op(forKey: Self.opKey(Self.dayKey(Self.stretch)))?.type == .delete)
    }

    /// The day's value is read as the JS compares it (`today =
    /// todayValueScaled(entries) || 0; today >= 1`), for a value no writer
    /// of the app stores but a hand-written record can. The JS (node, the
    /// store's own tapToggle): `"1"`, `true` and `[1]` are done, so the tap
    /// clears the day (a light haptic, no answer); `"0"`, `"abc"`, `[2, 3]`,
    /// `null` and `false` are not, so it logs 1 (medium).
    @Test func aToggleReadsTheDayAsTheJSComparesIt() async throws {
        let cases: [(held: JSONValue, done: Bool)] = [
            ("1", true), (true, true), ([1], true), ("0", false), ("abc", false), ([2, 3], false), (.null, false), (false, false),
        ]
        for (held, done) in cases {
            let odd = Self.entry(Self.stretch, "3koddtoggl01", ["date": .string(Self.today), "value": held, "createdAt": "2026-10-18T06:00:00.000Z"])
            let rig = try await Self.rig([Self.stretch, odd])
            let store = rig.store
            let answer = store.tapToggle(Self.stretch, entries: store.entriesByTracker[Self.stretch.uri] ?? [])
            #expect(answer == (done ? nil : OkResult(ok: true)), "\(held)")
            #expect(rig.haptics.fired == [done ? .light : .medium], "\(held)")
            #expect(rig.outbox.op(forKey: Self.opKey(Self.dayKey(Self.stretch)))?.type == (done ? .delete : .put), "\(held)")
            #expect(store.entriesByTracker[Self.stretch.uri]?.map(\.value["value"]) == (done ? [] : [1]), "\(held)")
        }
    }

    /// An archived tracker's day that reads as done is cleared silently, as
    /// the JS's clearDay has no archived check (JS: no answer, a light
    /// haptic, no toast, a delete).
    @Test func anArchivedToggleDayThatReadsDoneIsCleared() async throws {
        let old = Self.tracker(.number, "3koldtoggl22", ["inputMethod": "toggle", "archivedAt": "2026-10-10T08:00:00.000Z"])
        let held = Self.entry(old, "3koddtoggl02", ["date": .string(Self.today), "value": "5", "createdAt": "2026-10-18T06:00:00.000Z"])
        let rig = try await Self.rig([old, held])
        #expect(rig.store.tapToggle(old, entries: rig.store.entriesByTracker[old.uri] ?? []) == nil)
        #expect(rig.haptics.fired == [.light] && rig.toasts.toasts.isEmpty && rig.store.entriesByTracker[old.uri] == [])
        #expect(rig.outbox.op(forKey: Self.opKey(Self.dayKey(old)))?.type == .delete)
    }

    // MARK: editDay

    /// An edit keeps the held `createdAt` and visibility and the backfill
    /// flag, drops `auto`, and never writes `updatedAt` (01 correction 10);
    /// a note given is trimmed, an empty one or a `String?` that is nil takes
    /// it off, and one left out keeps it.
    @Test func editDayKeepsWhatTheDayHad() async throws {
        let held = Self.entry(Self.run, Self.dayKey(Self.run, "2026-10-10"), [
            "date": "2026-10-10", "value": 80, "visibility": "public", "createdAt": "2026-10-10T12:00:00.000Z", "auto": true,
            "backfill": true, "note": "imported",
        ])
        let rig = try await Self.rig([Self.run, held])
        let store = rig.store
        #expect(store.editDay(Self.run, date: "2026-10-10", value: 90) == OkResult(ok: true))
        var value = try #require(store.entriesByTracker[Self.run.uri]?.first?.value)
        #expect(value == [
            "$type": .string(Self.entryNS), "tracker": .string(Self.run.uri), "trackerKind": "number", "date": "2026-10-10", "value": 90,
            "visibility": "public", "createdAt": "2026-10-10T12:00:00.000Z", "note": "imported", "backfill": true,
        ])
        store.editDay(Self.run, date: "2026-10-10", value: 91, note: "  hilly ")
        #expect(store.entriesByTracker[Self.run.uri]?.first?.value["note"] == "hilly")
        store.editDay(Self.run, date: "2026-10-10", value: 92, note: "")
        value = try #require(store.entriesByTracker[Self.run.uri]?.first?.value)
        #expect(value["note"] == nil && value["updatedAt"] == nil && value["createdAt"] == "2026-10-10T12:00:00.000Z")
        // A `String?` that is nil reaches the parameter as `.some(nil)`: it
        // clears, as "" does (02 §2.25 #22), and never writes the text "null".
        store.editDay(Self.run, date: "2026-10-10", value: 93, note: "kept")
        #expect(store.entriesByTracker[Self.run.uri]?.first?.value["note"] == "kept")
        let none: String? = nil
        store.editDay(Self.run, date: "2026-10-10", value: 94, note: none)
        #expect(store.entriesByTracker[Self.run.uri]?.first?.value["note"] == nil)
        store.editDay(Self.run, date: Self.today, value: 3, note: none)
        value = try #require(store.entriesByTracker[Self.run.uri]?.last?.value)
        #expect(value["note"] == nil && value["createdAt"] == .string(Self.now) && value["visibility"] == "unlisted")
        #expect(rig.outbox.op(forKey: Self.opKey(Self.dayKey(Self.run)))?.record?["note"] == nil)
    }

    // MARK: applyPreset

    @Test func aPresetLogsItsValueAndNote() async throws {
        let rig = try await Self.rig([Self.water])
        let store = rig.store
        #expect(store.applyPreset(Self.water, preset: nil) == nil)
        #expect(store.applyPreset(Self.water, preset: Preset(raw: ["value": .null])) == nil)
        #expect(store.applyPreset(Self.water, preset: Preset(raw: [:])) == nil)
        let coffee = Preset(raw: ["value": 2, "op": "add", "note": "coffee"])
        #expect(store.applyPreset(Self.water, preset: coffee) == OkResult(ok: true))
        #expect(store.applyPreset(Self.water, preset: coffee, note: "  tea ") == OkResult(ok: true))
        let value = try #require(store.entriesByTracker[Self.water.uri]?.first?.value)
        #expect(value["value"] == 4 && value["note"] == "tea")
        store.applyPreset(Self.water, preset: Preset(raw: ["value": 1, "op": "set", "note": "coffee"]), note: "   ")
        #expect(store.entriesByTracker[Self.water.uri]?.first?.value["note"] == "coffee")
    }

    // MARK: 02 §5.16 #9, list entries

    /// Text and choice both empty is refused; text is trimmed into `note`
    /// with `value: 1`; of six photos four are kept.
    @Test func aListEntryIsTrimmedAndCapped() async throws {
        let rig = try await Self.rig([Self.garden])
        let store = rig.store
        #expect(store.addListEntry(Self.garden, text: "  ", choice: "") == OkResult(ok: false))
        let photos = (1...6).map { EntryImage(raw: ["alt": .string("p\($0)"), "image": ["$link": .string("bafyimg\($0)")]]) }
        #expect(store.addListEntry(Self.garden, text: " Planted garlic ", images: photos) == OkResult(ok: true, rkey: "3kentrytid001"))
        let row = try #require(store.entriesByTracker[Self.garden.uri]?.first)
        #expect(row.value == [
            "$type": .string(Self.entryNS), "tracker": .string(Self.garden.uri), "trackerKind": "list", "date": .string(Self.today),
            "value": 1, "visibility": "public", "createdAt": .string(Self.now), "note": "Planted garlic",
            "images": .array(photos.prefix(4).map(\.json)),
        ])
        #expect(rig.queued() == [Self.opKey("3kentrytid001")])
    }

    /// 00 §3.17: a replayed entry carries its moment, which is its
    /// `createdAt` and picks its day; a past `date` still stamps now
    /// (02 §2.25 #12).
    @Test func aReplayedListEntryKeepsItsMoment() async throws {
        let rig = try await Self.rig([Self.garden])
        rig.clock.advance(by: 6 * 3600)
        let wrote = try #require(JSDate.parse("2026-10-18T22:30:00.000Z", cal: rig.clock.cal))
        rig.store.addListEntry(Self.garden, text: "late", at: wrote)
        rig.store.addListEntry(Self.garden, text: "past", date: "2026-10-01")
        let rows = rig.store.entriesByTracker[Self.garden.uri] ?? []
        #expect(rows.map(\.value["date"]) == ["2026-10-01", .string(Self.today)])
        #expect(rows.map(\.value["createdAt"]) == ["2026-10-19T01:20:00.000Z", "2026-10-18T22:30:00.000Z"])
    }

    /// An edit keeps the date, `createdAt` and visibility, writes no
    /// `updatedAt` (01 correction 10), takes off what is emptied, and is
    /// refused when the text and the choice would both be empty.
    @Test func aListEditKeepsTheEntrysPlace() async throws {
        let page = Self.entry(Self.garden, "3kgardenent2", ["date": .string(Self.yesterday), "value": 1, "createdAt": "2026-10-17T09:00:00.000Z",
                                                            "note": "Watered", "title": "Evening", "choice": "beds",
                                                            "images": [["alt": "beds"]]])
        let rig = try await Self.rig([Self.garden, page])
        let store = rig.store
        #expect(store.editListEntry(Self.garden, entry: page, text: " Watered twice ", images: []) == OkResult(ok: true))
        var value = try #require(store.entriesByTracker[Self.garden.uri]?.first?.value)
        #expect(value == [
            "$type": .string(Self.entryNS), "tracker": .string(Self.garden.uri), "trackerKind": "list", "visibility": "unlisted",
            "date": .string(Self.yesterday), "value": 1, "createdAt": "2026-10-17T09:00:00.000Z", "note": "Watered twice",
            "title": "Evening", "choice": "beds",
        ])
        #expect(store.editListEntry(Self.garden, entry: page, text: "", choice: "") == OkResult(ok: false))
        #expect(store.editListEntry(Self.garden, entry: page, text: "", title: "  ") == OkResult(ok: true))
        value = try #require(store.entriesByTracker[Self.garden.uri]?.first?.value)
        #expect(value["note"] == nil && value["title"] == nil && value["choice"] == "beds" && value["images"] == [["alt": "beds"]])
        #expect(rig.queued() == [Self.opKey("3kgardenent2")])
        // A `String?` that is nil reaches `title` as `.some(nil)`: it takes
        // the title off (02 §2.25 #22), and never writes the text "null".
        let none: String? = nil
        #expect(store.editListEntry(Self.garden, entry: page, title: none) == OkResult(ok: true))
        value = try #require(store.entriesByTracker[Self.garden.uri]?.first?.value)
        #expect(value["title"] == nil && value["note"] == "Watered" && rig.outbox.op(forKey: Self.opKey("3kgardenent2"))?.record?["title"] == nil)
    }

    // MARK: 02 §5.16 #10, dataset rows

    /// A cell with no key is dropped and the row has no `value` key (R15).
    @Test func aDatasetRowHasNoValue() async throws {
        let rig = try await Self.rig([Self.lift])
        let store = rig.store
        #expect(store.addRow(Self.lift, fields: Self.cells([["key": "reps", "value": 5], ["value": 3]])) == OkResult(ok: true, rkey: "3kentrytid001"))
        let value = try #require(store.entriesByTracker[Self.lift.uri]?.first?.value)
        #expect(value["fields"] == [["key": "reps", "value": 5]] && value["value"] == nil)
        #expect(value["trackerKind"] == "dataset" && value["createdAt"] == .string(Self.now) && value["date"] == .string(Self.today))
        #expect(store.addRow(Self.lift, fields: Self.cells([["value": 3], ["key": .null]])) == OkResult(ok: false))
        let row = try #require(store.entriesByTracker[Self.lift.uri]?.first)
        #expect(store.editRow(Self.lift, entry: row, fields: Self.cells([["key": "reps", "value": 6], ["text": "x"]]), note: " strong ")
            == OkResult(ok: true))
        let edited = try #require(store.entriesByTracker[Self.lift.uri]?.first?.value)
        #expect(edited["fields"] == [["key": "reps", "value": 6]] && edited["note"] == "strong" && edited["value"] == nil)
        #expect(edited["createdAt"] == .string(Self.now) && edited["updatedAt"] == nil)
    }

    // MARK: 02 §5.16 #11, restore

    /// A delete undone before a flush leaves a put for that key in the
    /// outbox, and the row back in the list.
    @Test func aRestoreBeforeAFlushTakesTheDeletesPlace() async throws {
        let page = Self.entry(Self.garden, "3kgardenent1", ["date": .string(Self.yesterday), "value": 1, "createdAt": "2026-10-17T16:00:00.000Z",
                                                            "note": "Weeded"])
        let rig = try await Self.rig([Self.garden, page])
        let store = rig.store
        store.deleteListEntry(Self.garden, entry: page)
        #expect(store.entriesByTracker[Self.garden.uri] == [])
        #expect(rig.outbox.op(forKey: Self.opKey(page.rkey))?.type == .delete)
        store.restoreEntry(Self.garden, entry: page)
        let op = try #require(rig.outbox.op(forKey: Self.opKey(page.rkey)))
        #expect(op.type == .put && op.record == page.value && rig.queued() == [Self.opKey(page.rkey)])
        #expect(store.entriesByTracker[Self.garden.uri] == [page])
        // Already there: nothing.
        store.restoreEntry(Self.garden, entry: page)
        #expect(store.entriesByTracker[Self.garden.uri]?.count == 1)
    }

    /// `restoreEntry` sorts by `createdAt`, else the key (02 §2.25 #2), not
    /// by day.
    @Test func aRestoreSortsByCreatedAt() async throws {
        let late = Self.entry(Self.garden, "3kaaaa", ["date": "2026-10-01", "value": 1, "createdAt": "2026-10-18T10:00:00.000Z", "note": "a"])
        let early = Self.entry(Self.garden, "3kbbbb", ["date": "2026-10-18", "value": 1, "createdAt": "2026-10-02T10:00:00.000Z", "note": "b"])
        let rig = try await Self.rig([Self.garden, late])
        rig.store.restoreEntry(Self.garden, entry: early)
        #expect(rig.store.entriesByTracker[Self.garden.uri]?.map(\.rkey) == ["3kbbbb", "3kaaaa"])
    }

    // MARK: setEntryVisibility

    @Test func visibilityChangesOneEntry() async throws {
        let page = Self.entry(Self.garden, "3kgardenent1", ["date": .string(Self.yesterday), "value": 1, "createdAt": "2026-10-17T16:00:00.000Z",
                                                            "note": "Weeded"])
        let rig = try await Self.rig([Self.garden, page])
        let store = rig.store
        #expect(store.setEntryVisibility(Self.garden, entry: page, visibility: .unlisted) == OkResult(ok: true))
        #expect(rig.outbox.count(for: Self.me) == 0)
        #expect(store.setEntryVisibility(Self.garden, entry: page, visibility: .public) == OkResult(ok: true))
        var expected = page.value
        expected["visibility"] = "public"
        let row = try #require(store.entriesByTracker[Self.garden.uri]?.first)
        #expect(row.value == expected && row.uri == page.uri && row.cid == page.cid)
        #expect(rig.outbox.op(forKey: Self.opKey(page.rkey))?.record == expected)
        // The passed entry is read (02 §2.9): `page` is still unlisted, so
        // unlisted writes nothing; the held public row does.
        #expect(store.setEntryVisibility(Self.garden, entry: page, visibility: .unlisted) == OkResult(ok: true))
        #expect(store.entriesByTracker[Self.garden.uri]?.first?.value["visibility"] == "public")
        #expect(store.setEntryVisibility(Self.garden, entry: row, visibility: .unlisted) == OkResult(ok: true))
        #expect(store.entriesByTracker[Self.garden.uri]?.first?.value["visibility"] == "unlisted")
        #expect(store.setEntryVisibility(Self.garden, entry: RepoRecord(uri: "", rkey: "", collection: Self.entryNS, value: [:]),
                                         visibility: .public) == OkResult(ok: false))
    }

    // MARK: Spaces

    /// A tracker kept in a space: its entries are written there (the op's
    /// key names the space, the row's URI is the space form), and a clear
    /// deletes there.
    @Test func aSpaceTrackersEntriesStayInItsSpace() async throws {
        let secret = Self.tracker(.number, "3ksecretnm22", ["inputMethod": "counter"], space: Self.personal)
        let rig = try await Self.rig()
        let store = rig.store
        store.stepCounter(secret, delta: 2)
        let rkey = Self.dayKey(secret)
        let row = try #require(store.entriesByTracker[secret.uri]?.first)
        #expect(row.space == Self.personal
            && row.uri == SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: Self.me, collection: Self.entryNS, rkey: rkey))
        #expect(rig.queued() == [Self.opKey(rkey, space: Self.personal)])
        store.clearDay(secret)
        #expect(rig.outbox.op(forKey: Self.opKey(rkey, space: Self.personal))?.type == .delete)
    }

    // MARK: Games

    /// A match made in play, its rounds totalled as they come, ended with
    /// a derived result, corrected (the result follows the new scores), a
    /// hand-picked result kept through a correction, and one op throughout.
    @Test func aMatchIsPlayedEndedAndCorrected() async throws {
        let rig = try await Self.rig([Self.darts])
        let store = rig.store
        #expect(store.startGameSession(Self.darts, opponent: " Mira ") == OkResult(ok: true, rkey: "3kentrytid001"))
        let session = try #require(store.entriesByTracker[Self.darts.uri]?.first)
        #expect(session.value["rounds"] == [] && session.value["opponent"] == "Mira" && session.value["startedAt"] == .string(Self.now))
        store.addGameRound(Self.darts, session: session, round: Self.played(["fields": [["key": "score", "value": 60]],
                                                                             "oppFields": [["key": "score", "value": 41]]]))
        store.addGameRound(Self.darts, session: session, round: Self.played(["fields": [["key": "score", "value": 26]], "oppFields": [], "note": "x"]))
        var value = try #require(store.entriesByTracker[Self.darts.uri]?.first?.value)
        #expect(value["value"] == 86 && value["rounds"] == [
            ["index": 0, "fields": [["key": "score", "value": 60]], "oppFields": [["key": "score", "value": 41]]],
            ["index": 1, "fields": [["key": "score", "value": 26]]],
        ])
        rig.clock.advance(by: 600)
        #expect(store.endGameSession(Self.darts, session: session) == OkResult(ok: true))
        value = try #require(store.entriesByTracker[Self.darts.uri]?.first?.value)
        #expect(value["result"] == "win" && value["endedAt"] == "2026-10-18T19:30:00.000Z")
        store.editGameRound(Self.darts, session: session, index: 0, round: Self.played(["fields": [["key": "score", "value": 1]],
                                                                                        "oppFields": [["key": "score", "value": 41]]]))
        value = try #require(store.entriesByTracker[Self.darts.uri]?.first?.value)
        #expect(value["result"] == "loss" && value["value"] == 27 && value["endedAt"] == "2026-10-18T19:30:00.000Z")
        store.setGameResult(Self.darts, session: session, result: .draw)
        store.deleteGameRound(Self.darts, session: session, index: 0)
        value = try #require(store.entriesByTracker[Self.darts.uri]?.first?.value)
        #expect(value["result"] == "draw" && value["value"] == 26 && value["rounds"] == [["index": 0, "fields": [["key": "score", "value": 26]]]])
        store.setGameOpponent(Self.darts, session: session, opponent: "  ")
        #expect(store.entriesByTracker[Self.darts.uri]?.first?.value["opponent"] == nil)
        #expect(rig.queued() == [Self.opKey("3kentrytid001")] && store.entriesByTracker[Self.darts.uri]?.first?.value["updatedAt"] == nil)
        #expect(rig.outbox.op(forKey: Self.opKey("3kentrytid001"))?.record == store.entriesByTracker[Self.darts.uri]?.first?.value)
        // No match at that key: refused.
        let gone = RepoRecord(uri: "", rkey: "3kgone", collection: Self.entryNS, value: [:])
        #expect(store.addGameRound(Self.darts, session: gone, round: GameRound()) == OkResult(ok: false))
        #expect(store.endGameSession(Self.darts, session: gone) == OkResult(ok: false))
        store.cancelGameSession(Self.darts, session: session)
        #expect(store.entriesByTracker[Self.darts.uri] == [] && rig.outbox.op(forKey: Self.opKey("3kentrytid001"))?.type == .delete)
    }

    /// `{ ...r, index: i }` over a match whose rounds are not all objects (a
    /// hand-written record): the JS (node, the store's deleteGameRound)
    /// spreads a string's units and a list's items under their indexes and
    /// nothing of `null`, a number or a boolean, and totals what is left.
    @Test func aRoundTakenOutSpreadsTheRestAsTheJSDoes() async throws {
        let odd = Self.entry(Self.darts, "3koddmatch01", [
            "date": .string(Self.today), "rounds": ["ab", [7, 8], .null, 5, true, ["index": 9, "fields": [["key": "score", "value": 4]]]],
            "startedAt": "2026-10-18T19:00:00.000Z", "createdAt": "2026-10-18T19:00:00.000Z",
        ])
        let rig = try await Self.rig([Self.darts, odd])
        #expect(rig.store.deleteGameRound(Self.darts, session: odd, index: 2) == OkResult(ok: true))
        let value = try #require(rig.store.entriesByTracker[Self.darts.uri]?.first?.value)
        #expect(value["rounds"] == [
            ["0": "a", "1": "b", "index": 0], ["0": 7, "1": 8, "index": 1], ["index": 2], ["index": 3],
            ["index": 4, "fields": [["key": "score", "value": 4]]],
        ])
        #expect(value["value"] == 4)
    }

    /// A past match logged in one go: its rounds numbered, made, started
    /// and ended now, totalled and its result stamped.
    @Test func aPastMatchIsLoggedInOneGo() async throws {
        let rig = try await Self.rig([Self.darts])
        let result = rig.store.logGameSession(Self.darts, rounds: [Self.played(["fields": [["key": "score", "value": 5]],
                                                                                "oppFields": [["key": "score", "value": 9]]])],
                                              opponent: " Ana ", date: Self.yesterday)
        #expect(result == OkResult(ok: true, rkey: "3kentrytid001"))
        #expect(rig.store.entriesByTracker[Self.darts.uri]?.first?.value == [
            "$type": .string(Self.entryNS), "tracker": .string(Self.darts.uri), "trackerKind": "game", "date": .string(Self.yesterday),
            "rounds": [["index": 0, "fields": [["key": "score", "value": 5]], "oppFields": [["key": "score", "value": 9]]]],
            "startedAt": .string(Self.now), "endedAt": .string(Self.now), "visibility": "unlisted", "createdAt": .string(Self.now),
            "opponent": "Ana", "value": 5, "result": "loss",
        ])
    }

    // MARK: 02 §5.25 and check-shell, signed out

    /// With no account every entry action refuses with its failure value
    /// before anything changes: nothing in state, the outbox, the toasts or
    /// the haptics, and `status` stays idle. check-shell's calls: the
    /// logging, counter, toggle, list, dataset and game writers, restore and
    /// visibility; the round edits, the end and the corrections refuse with
    /// no match held.
    @Test func signedOutEveryEntryActionRefuses() async throws {
        let rig = try StoreRig(tids: Self.tids)
        let store = rig.store
        store.reset()
        let entry = RepoRecord(uri: "", rkey: "e1", collection: Self.entryNS,
                               value: ["tracker": .string(Self.run.uri), "trackerKind": "number", "date": "2026-10-20", "value": 5])
        let before = store.snapshot
        let no = OkResult(ok: false)
        #expect(store.logNumber(Self.run, value: 5) == no)
        #expect(store.applyPreset(Self.run, preset: Preset(raw: ["value": 5])) == no)
        #expect(store.editDay(Self.run, date: "2026-10-20", value: 7) == no)
        store.clearDay(Self.run, date: "2026-10-20")
        #expect(store.tapToggle(Self.stretch, entries: []) == no)
        store.untapToggle(Self.stretch, entries: [])
        #expect(store.stepCounter(Self.water, delta: 1) == CounterResult(ok: false))
        #expect(store.addListEntry(Self.garden, text: "Planted garlic") == no)
        #expect(store.editListEntry(Self.garden, entry: entry, text: "Planted onions") == no)
        store.deleteListEntry(Self.garden, entry: entry)
        #expect(store.addRow(Self.lift, fields: Self.cells([["key": "reps", "value": 5]])) == no)
        #expect(store.editRow(Self.lift, entry: entry, fields: Self.cells([["key": "reps", "value": 6]])) == no)
        store.deleteRow(Self.lift, entry: entry)
        #expect(store.startGameSession(Self.darts) == no)
        #expect(store.logGameSession(Self.darts, rounds: [Self.played(["score": 60])]) == no)
        #expect(store.addGameRound(Self.darts, session: entry, round: GameRound()) == no)
        #expect(store.editGameRound(Self.darts, session: entry, index: 0, round: GameRound()) == no)
        #expect(store.deleteGameRound(Self.darts, session: entry, index: 0) == no)
        #expect(store.endGameSession(Self.darts, session: entry) == no)
        #expect(store.setGameResult(Self.darts, session: entry, result: .win) == no)
        #expect(store.setGameOpponent(Self.darts, session: entry, opponent: "Mira") == no)
        store.deleteGameSession(Self.darts, session: entry)
        store.cancelGameSession(Self.darts, session: entry)
        store.restoreEntry(Self.run, entry: entry)
        #expect(store.setEntryVisibility(Self.run, entry: entry, visibility: .public) == no)
        #expect(store.snapshot == before && store.status == .idle && store.entriesByTracker.isEmpty)
        #expect(rig.outbox.count(for: Self.me) == 0 && rig.log.appends == 0)
        #expect(rig.toasts.toasts.isEmpty && rig.haptics.fired.isEmpty && rig.timers.waiting == 0)
        await store.backgroundWork()
        #expect(rig.services.calls.isEmpty)
    }

    // MARK: GameScoring

    static let bowls = tracker(.game, "3kbowlgame22", ["format": "versus", "roundFields": [["key": "pins", "type": "number", "scale": 1]],
                                                     "scoring": ["key": "pins", "aggregation": "mean", "direction": "high"]])
    static let golf = tracker(.game, "3kgolfgame22", ["format": "solo", "roundFields": [["key": "strokes", "type": "number"]],
                                                     "scoring": ["key": "strokes", "aggregation": "sum", "direction": "low"]])
    static let chess = tracker(.game, "3kchessgam22", ["format": "versus", "resultMode": "manual"])
    static let cricket = tracker(.game, "3kcricketg22", ["format": "versus", "entryMode": "cricket"])

    static func round(_ key: String, _ mine: JSONValue?, _ opp: JSONValue? = nil) -> JSONValue {
        var out: JSONObject = ["fields": mine.map { [["key": .string(key), "value": $0]] } ?? []]
        if let opp { out["oppFields"] = [["key": .string(key), "value": opp]] }
        return .object(out)
    }

    /// normalizeRound: keyed objects only, `oppFields` only when anything
    /// is left, every other key dropped.
    @Test func normalizeRoundKeepsKeyedCells() {
        #expect(GameScoring.normalizeRound(Self.played(["fields": [["key": "a", "value": 1], ["value": 2], .null, "x", ["key": .null], [1]],
                                                        "oppFields": [["value": 1]], "note": "n"])).raw == ["fields": [["key": "a", "value": 1]]])
        #expect(GameScoring.normalizeRound(Self.played(["fields": "no", "oppFields": [["key": "b"]]])).raw
            == ["fields": [], "oppFields": [["key": "b"]]])
        #expect(GameScoring.normalizeRound(nil).raw == ["fields": []])
    }

    /// withGameTotal: the scored total at the column's scale, a count of
    /// rounds, a Cricket match's points; nothing to total takes `value` off;
    /// no scoring key leaves it.
    @Test func withGameTotalWritesThePlayersTotal() {
        let rounds: JSONValue = [Self.round("score", 60, 41), Self.round("score", 26)]
        #expect(GameScoring.withGameTotal(Self.darts, ["rounds": rounds])["value"] == 86)
        #expect(GameScoring.withGameTotal(Self.darts, ["rounds": [], "value": 9])["value"] == nil)
        // mean of 7.5 and 8.2 pins = 7.85, stored at scale 1 as 79 (Math.round(78.5)).
        #expect(GameScoring.scoringScale(Self.bowls) == 1)
        #expect(GameScoring.withGameTotal(Self.bowls, ["rounds": [Self.round("pins", 75), Self.round("pins", 82)]])["value"] == 79)
        let count = Self.tracker(.game, "3kcount", ["scoring": ["key": "score", "aggregation": "count"],
                                                    "roundFields": [["key": "score", "scale": 2]]])
        #expect(GameScoring.scoringScale(count) == 0)
        #expect(GameScoring.withGameTotal(count, ["rounds": [Self.round("score", nil), Self.round("x", 1), "junk"]])["value"] == 3)
        #expect(GameScoring.withGameTotal(Self.chess, ["rounds": [], "value": 4])["value"] == 4)
        let marks: JSONValue = [["index": 0, "fields": [["key": "n20", "value": 3]]], ["index": 1, "fields": [["key": "n20", "value": 2]]]]
        #expect(GameScoring.withGameTotal(Self.cricket, ["rounds": marks])["value"] == 40)
        #expect(GameScoring.withGameTotal(Self.cricket, [:])["value"] == 0)
    }

    /// stampResult: a picked result wins; with none a derived mode asks the
    /// scores; manual and solo (none) derive nothing, and leave what the
    /// record had.
    @Test func stampResultTakesThePickOrTheScores() {
        let lost: JSONObject = ["rounds": [Self.round("score", 10, 20)]]
        #expect(GameScoring.stampResult(Self.darts, lost)["result"] == "loss")
        #expect(GameScoring.stampResult(Self.darts, lost, explicit: .win)["result"] == "win")
        #expect(GameScoring.stampResult(Self.chess, ["rounds": [], "result": "draw"])["result"] == "draw")
        #expect(GameScoring.stampResult(Self.darts, ["rounds": [Self.round("score", 10)]])["result"] == nil)
        #expect(GameScoring.resultMode(Self.golf) == "none" && GameScoring.resultMode(Self.chess) == "manual")
        #expect(GameScoring.resultMode(Self.darts) == "derived")
        #expect(GameScoring.stampResult(Self.golf, ["rounds": [Self.round("strokes", 3, 9)]])["result"] == nil)
        #expect(GameScoring.stampResult(Self.chess, lost)["result"] == nil)
        // Golf's lower total wins once it is derived.
        let golfDerived = Self.tracker(.game, "3kgolf2", ["format": "versus", "scoring": ["key": "strokes", "direction": "low"]])
        #expect(GameScoring.stampResult(golfDerived, ["rounds": [Self.round("strokes", 3, 9)]])["result"] == "win")
    }

    /// withRounds: a match in play only re-totals; a finished one whose
    /// result came from its scores follows the new scores; a hand-picked
    /// result (not the old scores') stays; a manual game's never moves.
    @Test func withRoundsFollowsTheScoresOnlyWhereTheyDecided() {
        let won: JSONValue = [Self.round("score", 60, 30)]
        let now: [JSONValue] = [Self.round("score", 10, 30)]
        let live = GameScoring.withRounds(Self.darts, current: ["rounds": won], rounds: now)
        #expect(live["value"] == 10 && live["result"] == nil)
        let derived = GameScoring.withRounds(Self.darts, current: ["rounds": won, "endedAt": "t", "result": "win"], rounds: now)
        #expect(derived["result"] == "loss" && derived["endedAt"] == "t")
        let unscored = GameScoring.withRounds(Self.darts, current: ["rounds": won, "endedAt": "t"], rounds: now)
        #expect(unscored["result"] == "loss")
        let picked = GameScoring.withRounds(Self.darts, current: ["rounds": won, "endedAt": "t", "result": "draw"], rounds: now)
        #expect(picked["result"] == "draw" && picked["value"] == 10)
        let manual = GameScoring.withRounds(Self.chess, current: ["rounds": [], "result": "win"], rounds: [])
        #expect(manual["result"] == "win")
        let lostNow = GameScoring.withRounds(Self.darts, current: ["rounds": won, "result": "win"], rounds: [Self.round("score", 1)])
        #expect(lostNow["result"] == nil && lostNow["value"] == 1)
    }
}
