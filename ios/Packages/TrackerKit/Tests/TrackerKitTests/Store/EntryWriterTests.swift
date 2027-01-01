// The entry writers over the store (docs/ios/port/02-store.md §5.16, §2.11 to
// §2.13): what each leaves in the state, queues and says. The host is never
// asked: every write is on this device first.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct EntryWriterTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    /// A tracker of the account's, in the state only.
    private func own(_ substrate: Substrate, _ rkey: String, _ value: JSONObject = [:], space: String? = nil) async -> RepoRecord {
        if store.did == nil { await world.signIn() }
        let tracker = V.row(substrate.rawValue, rkey, space: space, value)
        store.trackers.append(tracker)
        return tracker
    }

    private func entries(_ tracker: RepoRecord) -> [RepoRecord] { store.entries(for: tracker.uri) }
    private func only(_ tracker: RepoRecord) throws -> RepoRecord {
        #expect(entries(tracker).count == 1)
        return try #require(entries(tracker).first)
    }

    private static let today = "2026-10-18"
    private static let now = "2026-10-18T19:20:00.000Z"

    // MARK: Numbers

    /// §5.16 1.
    @Test func numberUpsert() async throws {
        let run = await own(.number, "run")
        #expect(store.logNumber(run, value: 5) == OkResult(ok: true))
        let rkey = deterministicEntryRkey(trackerUri: run.uri, date: Self.today)
        let entry: JSONObject = ["$type": "app.ethogram.entry", "tracker": .string(run.uri), "trackerKind": "number",
                                 "date": .string(Self.today), "value": 5, "visibility": "unlisted", "createdAt": .string(Self.now)]
        #expect(try only(run) == RepoRecord(uri: V.uri("entry", rkey), rkey: rkey, collection: "\(V.ns).entry", value: entry))
        #expect(world.queued.map(\.key) == ["\(V.me)::app.ethogram.entry::\(rkey)"] && world.queued[0].record == entry)
        #expect(world.queued[0].type == .put && world.sync.pending == 1)

        store.logNumber(run, value: 3, op: .add)
        #expect(try only(run).entry.value == 8)
        #expect(world.queued.count == 1 && world.queued[0].record?["value"] == 8)

        store.clearDay(run)
        #expect(entries(run).isEmpty && world.queuedKeys == ["delete entry/\(rkey)"])
        #expect(world.messages.isEmpty && world.haptics.felt.isEmpty)
    }

    /// A note is kept as given, and by the day when it is logged again; another
    /// day is another entry, in its place by time.
    @Test func numberDaysAndNotes() async throws {
        let run = await own(.number, "run", ["visibility": "public"])
        store.logNumber(run, value: 5, note: " Easy ")
        #expect(try only(run).value["note"] == " Easy " && only(run).value["visibility"] == "public")
        store.logNumber(run, value: 6)
        store.logNumber(run, value: 1, op: .add, note: "")
        #expect(try only(run).value["note"] == " Easy " && only(run).entry.value == 7 && world.queued[0].record?["note"] == " Easy ")
        store.logNumber(run, value: 6, note: "Wet")
        #expect(try only(run).value["note"] == "Wet")
        store.clearDay(run)
        store.logNumber(run, value: 6)
        #expect(try only(run).value["note"] == nil, "a day cleared has none to keep")
        store.logNumber(run, value: 2, date: "2026-10-16", note: "")
        store.logNumber(run, value: 1, date: "")
        #expect(entries(run).map(\.dayValue) == [DayValue(date: "2026-10-16", value: 2), DayValue(date: Self.today, value: 1)])
        #expect(entries(run).allSatisfy { $0.value["note"] == nil } && world.queued.count == 2)
        // A day held as something that isn't a number counts from 0 (C-52),
        // and a figure past the ends of an integer stops there.
        let rkey = entries(run)[1].rkey
        store.changeEntry(rkey, of: run.uri) { $0.value["value"] = "7" }
        store.logNumber(run, value: 3, op: .add)
        #expect(entries(run)[1].entry.value == 3)
        store.changeEntry(rkey, of: run.uri) { $0.value["value"] = .int(.max) }
        store.logNumber(run, value: 1, op: .add)
        #expect(entries(run)[1].entry.value == .max)
    }

    /// When a past day was first written is what XP goes by
    /// (`XPWeights.lateDays`), so logging it again keeps that; today is written
    /// now.
    @Test func aPastDayKeepsWhenItWasWritten() async throws {
        let run = await own(.number, "run"), first: JSONValue = "2020-01-01T08:00:00.000Z"
        for date in ["2026-10-16", Self.today] {
            store.logNumber(run, value: 1, date: date)
            store.changeEntry(deterministicEntryRkey(trackerUri: run.uri, date: date), of: run.uri) { $0.value["createdAt"] = first }
            store.logNumber(run, value: 3, date: date)
        }
        #expect(entries(run).map(\.dayValue) == [DayValue(date: "2026-10-16", value: 3), DayValue(date: Self.today, value: 3)])
        #expect(entries(run).map { $0.value["createdAt"] } == [first, .string(Self.now)])
    }

    /// A day another app wrote too, under an rkey of its own (D-59): cleared,
    /// every record of it goes, one this app has logged over since included,
    /// and each can be put back.
    @Test func aDayTwoAppsWrote() async throws {
        let run = await own(.number, "run"), rkey = deterministicEntryRkey(trackerUri: run.uri, date: Self.today)
        func write(_ rkey: String, _ value: Int) {
            store.entriesByTracker[run.uri, default: []].append(V.row("entry", rkey, [
                "tracker": .string(run.uri), "trackerKind": "number", "date": .string(Self.today), "value": .int(value),
                "createdAt": "2026-10-18T10:18:00.000Z",
            ]))
        }
        store.logNumber(run, value: 5)
        store.logNumber(run, value: 1, date: "2026-10-17")
        write("3ktheirs", 7)
        let day = { Set(entries(run).filter { $0.value["date"]?.stringValue == Self.today }.map(\.rkey)) }
        let theirs = try #require(entries(run).first { $0.rkey == "3ktheirs" })
        #expect(Set(store.clearDay(run).map(\.rkey)) == [rkey, "3ktheirs"])
        #expect(day().isEmpty && entries(run).count == 1)
        #expect(Set(world.queuedKeys).isSuperset(of: ["delete entry/\(rkey)", "delete entry/3ktheirs"]) && world.queued.count == 3)

        // Logged over, it is off the screen and still on the host.
        store.restoreEntry(run, entry: theirs)
        store.logNumber(run, value: 2)
        #expect(day() == [rkey] && !world.queuedKeys.contains("delete entry/3ktheirs"))
        // Taking back what this app wrote leaves the other's, in view again.
        #expect(store.clearDay(run, own: true).map(\.rkey) == [rkey])
        #expect(day() == ["3ktheirs"] && !world.queuedKeys.contains("delete entry/3ktheirs"))
        store.logNumber(run, value: 2)
        let gone = store.clearDay(run)
        #expect(Set(gone.map(\.rkey)) == [rkey, "3ktheirs"] && day().isEmpty)
        #expect(world.queuedKeys.contains("delete entry/3ktheirs"))
        for entry in gone { store.restoreEntry(run, entry: entry) }
        #expect(day() == [rkey, "3ktheirs"] && entries(run).contains(theirs))
    }

    /// Something other than a number takes none of these.
    @Test func numbersOnly() async {
        let garden = await own(.list, "garden")
        #expect(store.logNumber(garden, value: 1) == OkResult(ok: false) && store.stepCounter(garden) == CounterResult(ok: false))
        #expect(store.editDay(garden, date: Self.today, value: 1) == OkResult(ok: false))
        store.clearDay(garden)
        #expect(store.entriesByTracker.isEmpty && world.queued.isEmpty && world.messages.isEmpty)
    }

    /// §5.16 2.
    @Test func guardrail() async throws {
        let run = await own(.number, "run", ["entry": ["max": 10], "scale": 0, "unit": "km"])
        let words = "Over the daily cap of 10 km"
        #expect(store.logNumber(run, value: 11) == OkResult(ok: false, refusal: .guardrail(words)))
        #expect(world.messages == [words] && entries(run).isEmpty && world.queued.isEmpty)
        // The day's whole counts, not what is added.
        store.logNumber(run, value: 8)
        #expect(store.logNumber(run, value: 3, op: .add).refusal == .guardrail(words))
        #expect(store.editDay(run, date: Self.today, value: 11).refusal == .guardrail(words))
        #expect(try only(run).entry.value == 8)
        // A counter's taps ask nothing of it, as on the web.
        #expect(store.stepCounter(run, delta: 5) == CounterResult(ok: true, value: 13))
    }

    /// §5.16 3: the store's copy says whether it is archived.
    @Test func archived() async {
        let run = await own(.number, "run", ["archivedAt": .string(Self.now)])
        let stale = V.row("number", "run")
        #expect(store.logNumber(stale, value: 1) == OkResult(ok: false, refusal: .archived))
        #expect(world.messages == ["This tracker is archived. Unarchive it to log."])
        #expect(store.stepCounter(run) == CounterResult(ok: false) && world.haptics.felt.isEmpty)
        #expect(store.entriesByTracker.isEmpty && world.queued.isEmpty)
        // A day with nothing on it is a log (00 C-304).
        #expect(store.editDay(run, date: Self.today, value: 2) == OkResult(ok: false, refusal: .archived))
        #expect(store.entriesByTracker.isEmpty && world.queued.isEmpty)
        // What is logged already can be corrected.
        let swim = await own(.number, "swim")
        #expect(store.logNumber(swim, value: 1).ok && store.toggleArchive(swim).ok)
        #expect(store.editDay(swim, date: Self.today, value: 2).ok)
    }

    /// §5.16 4.
    @Test func connected() async {
        let words = "It logs itself from another app, so there’s nothing to log by hand."
        let posts = await own(.number, "posts", ["connection": ["collection": "app.bsky.feed.post", "metric": "count"]])
        #expect(store.logNumber(posts, value: 1) == OkResult(ok: false, refusal: .connected))
        #expect(world.messages == [words])
        store.clearDay(posts)
        #expect(world.messages == [words] && world.queued.isEmpty && store.entriesByTracker.isEmpty)
        #expect(store.editDay(posts, date: Self.today, value: 1).refusal == .connected && !store.stepCounter(posts).ok)
        #expect(world.toasts.toasts.map(\.message) == [words, words, words] && world.messages == [words], "each says it, and only the last is up")
        #expect(world.haptics.felt.isEmpty)
    }

    /// §5.16 5.
    @Test func counter() async throws {
        let water = await own(.number, "water")
        store.logNumber(water, value: 3)
        world.clock.advance(seconds: 60)
        for n in 1 ... 10 { #expect(store.stepCounter(water) == CounterResult(ok: true, value: 3 + n)) }
        #expect(try only(water).entry.value == 13 && only(water).value["createdAt"] == .string(Self.now))
        #expect(world.queued.count == 1 && world.queued[0].record?["value"] == 13)
        #expect(store.stepCounter(water, delta: -20) == CounterResult(ok: true, value: 0))
        #expect(try only(water).entry.value == 0 && world.queued[0].record?["createdAt"] == .string(Self.now))
        #expect(world.haptics.felt == Array(repeating: .light, count: 11))
        // A day cleared counts from nothing again.
        store.clearDay(water)
        #expect(store.stepCounter(water, date: "") == CounterResult(ok: true, value: 1))
        // A tap keeps the day's note; one given with it replaces it.
        store.editDay(water, date: Self.today, value: 1, note: "Hot day")
        store.stepCounter(water)
        store.stepCounter(water, delta: -1, note: "")
        #expect(try only(water).value["note"] == "Hot day" && world.queued[0].record?["note"] == "Hot day")
        store.stepCounter(water, note: "Hotter")
        #expect(try only(water).value["note"] == "Hotter" && only(water).entry.value == 2)
    }

    /// §5.16 6.
    @Test func toggle() async throws {
        let stretch = await own(.number, "stretch")
        #expect(store.tapToggle(stretch, entries: entries(stretch), note: "Slow") == OkResult(ok: true))
        #expect(try only(stretch).entry.value == 1 && only(stretch).value["note"] == "Slow" && world.haptics.felt == [.medium])
        #expect(store.tapToggle(stretch, entries: entries(stretch)) == nil)
        #expect(entries(stretch).isEmpty && world.haptics.felt == [.medium, .light])
        #expect(world.queued.map(\.type) == [.delete])
        store.tapToggle(stretch, entries: [])
        store.untapToggle(stretch, entries: entries(stretch))
        #expect(entries(stretch).isEmpty)
        // A day answered no, with why: the tap makes it a yes and keeps the note.
        store.logNumber(stretch, value: 0, note: "Sore")
        store.tapToggle(stretch, entries: entries(stretch))
        #expect(try only(stretch).entry.value == 1 && only(stretch).value["note"] == "Sore")
    }

    /// One asked for while the app was closed is logged as it happened (00
    /// §3.17).
    @Test func toggledEarlier() async throws {
        let stretch = await own(.number, "stretch")
        let at = try #require(JSDate.parse("2026-10-17T21:05:00.000Z", cal: V.london))
        store.tapToggle(stretch, entries: [], at: at)
        #expect(try only(stretch).value["date"] == "2026-10-17" && only(stretch).value["createdAt"] == "2026-10-17T21:05:00.000Z")
        // The day it is about says whether it is done, not today.
        store.tapToggle(stretch, entries: entries(stretch), date: "2026-10-17")
        #expect(entries(stretch).isEmpty)
        store.tapToggle(stretch, entries: [], date: "2026-10-16", at: at)
        #expect(try only(stretch).value["date"] == "2026-10-16")
        store.untapToggle(stretch, entries: [], date: "2026-10-16")
        #expect(entries(stretch).isEmpty)
    }

    @Test func presets() async throws {
        let water = await own(.number, "water")
        #expect(store.applyPreset(water, preset: nil) == nil && store.applyPreset(water, preset: Preset(raw: ["value": .null])) == nil)
        #expect(store.applyPreset(water, preset: Preset(raw: ["value": 4, "note": "Bottle"])) == OkResult(ok: true))
        #expect(try only(water).entry.value == 4 && only(water).value["note"] == "Bottle")
        store.applyPreset(water, preset: Preset(raw: ["value": 2, "op": "add", "note": "Bottle"]), note: " Tea ")
        #expect(try only(water).entry.value == 6 && only(water).value["note"] == "Tea")
        store.applyPreset(water, preset: Preset(raw: ["value": 1, "op": "set"]), note: "  ")
        #expect(try only(water).entry.value == 1 && only(water).value["note"] == "Tea")
        store.applyPreset(water, preset: Preset(raw: ["value": 3, "note": "Bottle"]))
        #expect(try only(water).entry.value == 3 && only(water).value["note"] == "Tea", "a preset's own is for a day with none")
    }

    /// An edited day keeps when it was made and who sees it, never writes
    /// `updatedAt` (01's correction 10), and is no connection's any more.
    @Test func editedDay() async throws {
        let run = await own(.number, "run", ["visibility": "public"])
        let date = "2026-10-12", rkey = deterministicEntryRkey(trackerUri: run.uri, date: date)
        store.entriesByTracker[run.uri] = [V.row("entry", rkey, cid: "c1", [
            "tracker": .string(run.uri), "trackerKind": "number", "date": .string(date), "value": 5, "note": " Hilly ",
            "visibility": "unlisted", "auto": true, "backfill": true, "createdAt": "2026-10-12T12:00:00.000Z",
        ])]
        #expect(store.editDay(run, date: date, value: 7) == OkResult(ok: true))
        let edited: JSONObject = ["$type": "app.ethogram.entry", "tracker": .string(run.uri), "trackerKind": "number",
                                  "date": .string(date), "value": 7, "note": " Hilly ", "visibility": "unlisted",
                                  "backfill": true, "createdAt": "2026-10-12T12:00:00.000Z"]
        #expect(try only(run).value == edited && world.queued.map(\.record) == [edited])
        store.editDay(run, date: date, value: 7, note: " Flat ")
        #expect(try only(run).value["note"] == "Flat")
        store.editDay(run, date: date, value: 7, note: "")
        #expect(try only(run).value["note"] == nil)
        // A day not logged is logged.
        store.editDay(run, date: "2026-10-11", value: 1)
        #expect(entries(run).map(\.entry.date) == ["2026-10-11", date])
        #expect(entries(run)[0].value["visibility"] == "public" && entries(run)[0].value["createdAt"] == .string(Self.now))
        #expect(entries(run)[0].value["backfill"] == nil)
    }

    /// A number kept in a space is written there.
    @Test func inASpace() async throws {
        let pulse = await own(.number, "pulse", space: V.personal)
        store.logNumber(pulse, value: 58)
        let rkey = deterministicEntryRkey(trackerUri: pulse.uri, date: Self.today)
        #expect(try only(pulse).uri == V.uri(in: V.personal, "entry", rkey) && only(pulse).space == V.personal)
        store.clearDay(pulse)
        #expect(world.queued.map(\.space) == [V.personal] && world.queued[0].type == .delete)
    }

    // MARK: Time

    private func session(_ tracker: RepoRecord, _ rkey: String, _ startedAt: String, _ endedAt: String, _ value: Int) -> RepoRecord {
        V.row("entry", rkey, ["tracker": .string(tracker.uri), "trackerKind": "time", "date": .string(String(startedAt.prefix(10))),
                              "value": .int(value), "startedAt": .string(startedAt), "endedAt": .string(endedAt),
                              "createdAt": .string(endedAt)])
    }

    /// §5.16 7: a session belongs to the local day it started on.
    @Test func time() async throws {
        let reading = await own(.time, "reading")
        let result = store.addTimeEntry(reading, startedAt: "2026-10-18T23:30:00.000Z", endedAt: "2026-10-19T00:15:30.400Z",
                                        category: "  Deep ")
        let entry = try only(reading)
        #expect(result == OkResult(ok: true, rkey: entry.rkey))
        #expect(entry.value == ["$type": "app.ethogram.entry", "tracker": .string(reading.uri), "trackerKind": "time",
                                "date": "2026-10-19", "value": 2730, "startedAt": "2026-10-18T23:30:00.000Z",
                                "endedAt": "2026-10-19T00:15:30.400Z", "visibility": "unlisted", "createdAt": .string(Self.now),
                                "choice": "Deep"])
        let half = store.addTimeEntry(reading, startedAt: Self.now, endedAt: Self.now, note: "  ", durationSeconds: 59.5)
        #expect(store.entry(half.rkey ?? "", of: reading.uri)?.entry.value == 60 && entries(reading).allSatisfy { $0.value["note"] == nil })
        #expect(store.addTimeEntry(reading, startedAt: "then", endedAt: Self.now) == OkResult(ok: false))
        #expect(entries(reading).count == 2 && world.queued.count == 2)
    }

    /// §5.16 8.
    @Test func timeEdit() async throws {
        let reading = await own(.time, "reading")
        store.addTimeEntry(reading, startedAt: "2026-10-18T23:30:00.000Z", endedAt: "2026-10-19T00:15:30.400Z", category: "Deep", note: "Ch. 3")
        let entry = try only(reading)
        #expect(store.editTimeEntry(reading, entry: entry, startedAt: "2026-10-18T10:00:00Z", category: "") == OkResult(ok: true))
        let edited = try only(reading)
        #expect(edited.value["startedAt"] == "2026-10-18T10:00:00.000Z" && edited.value["endedAt"] == "2026-10-19T00:15:30.400Z")
        #expect(edited.value["value"] == 51330 && edited.value["date"] == "2026-10-18")
        #expect(edited.value["choice"] == nil && edited.value["note"] == "Ch. 3")
        #expect(edited.value["createdAt"] == entry.value["createdAt"] && edited.value["updatedAt"] == nil)
        #expect(world.queued.map(\.record) == [edited.value])
        // The words alone leave the times as they were stored.
        store.editTimeEntry(reading, entry: edited, category: " Slow ", note: .some(nil))
        #expect(try only(reading).value["choice"] == "Slow" && only(reading).value["note"] == nil)
        // An end before its start is a session of no length, on its day.
        store.editTimeEntry(reading, entry: edited, endedAt: "2026-10-18T09:00:00.000Z")
        #expect(try only(reading).value["value"] == 0)
        #expect(store.editTimeEntry(reading, entry: edited, endedAt: "later") == OkResult(ok: false))
        store.deleteTimeEntry(reading, entry: edited)
        #expect(entries(reading).isEmpty && world.queued.map(\.type) == [.delete])
    }

    /// §5.16 12, and an edit or a delete that settles one.
    @Test func doubleStops() async throws {
        let reading = await own(.time, "reading")
        let a = "2026-10-18T09:00:00.000Z", x1 = "2026-10-18T09:00:30.000Z", x2 = "2026-10-18T09:01:00.000Z"
        let sessions = [session(reading, "s1", a, x2, 60), session(reading, "s2", a, x1, 30),
                        session(reading, "s3", "2026-10-18T11:00:00.000Z", "2026-10-18T11:10:00.000Z", 600)]
        func again() { store.entriesByTracker[reading.uri] = sessions; store.findTimerConflicts() }
        again()
        #expect(store.timerConflicts == [SessionConflict(trackerUri: reading.uri, startedAt: a, sessions: [
            .init(rkey: "s2", endedAt: x1, seconds: 30), .init(rkey: "s1", endedAt: x2, seconds: 60),
        ])])
        #expect(store.resolveTimerConflict(trackerUri: reading.uri, drop: ["s1"], keep: "gone") == OkResult(ok: false))
        #expect(entries(reading).count == 3 && store.timerConflicts.count == 1 && world.queued.isEmpty)
        #expect(store.resolveTimerConflict(trackerUri: reading.uri, drop: ["s1", "never"], keep: "s2") == OkResult(ok: true))
        #expect(store.timerConflicts.isEmpty && entries(reading).map(\.rkey) == ["s2", "s3"])
        #expect(world.queuedKeys == ["delete entry/s1"])
        #expect(store.resolveTimerConflict(trackerUri: V.uri("time", "gone"), drop: ["s2"]) == OkResult(ok: false))

        store.restoreEntry(reading, entry: sessions[0])
        #expect(store.timerConflicts.count == 1, "an Undo brings it back")
        store.editTimeEntry(reading, entry: sessions[0], startedAt: "2026-10-18T09:00:01.000Z")
        #expect(store.timerConflicts.isEmpty)
        again()
        store.deleteTimeEntry(reading, entry: sessions[1])
        #expect(store.timerConflicts.isEmpty)
    }

    // MARK: Lists

    private static func photos(_ n: Int) -> [EntryImage] { (0 ..< n).map { EntryImage(raw: ["alt": .string("\($0)")]) } }

    /// §5.16 9.
    @Test func list() async throws {
        let garden = await own(.list, "garden")
        #expect(store.addListEntry(garden, text: "  ", choice: "") == OkResult(ok: false))
        let result = store.addListEntry(garden, text: " Planted garlic ", title: " Beds ", images: Self.photos(6))
        let entry = try only(garden)
        #expect(result == OkResult(ok: true, rkey: entry.rkey))
        #expect(entry.value == ["$type": "app.ethogram.entry", "tracker": .string(garden.uri), "trackerKind": "list",
                                "date": .string(Self.today), "value": 1, "visibility": "unlisted", "createdAt": .string(Self.now),
                                "note": "Planted garlic", "title": "Beds",
                                "images": [["alt": "0"], ["alt": "1"], ["alt": "2"], ["alt": "3"]]])
        store.addListEntry(garden, choice: " Weeds ", date: "2026-10-17", images: [])
        #expect(entries(garden).map(\.rkey).last == entry.rkey && entries(garden)[0].value["choice"] == "Weeds")
        #expect(entries(garden)[0].value["images"] == nil && entries(garden)[0].value["note"] == nil && world.queued.count == 2)
        let at = try #require(JSDate.parse("2026-10-16T22:00:00.000Z", cal: V.london))
        store.addListEntry(garden, text: "Dug", at: at)
        #expect(entries(garden)[0].value["date"] == "2026-10-16" && entries(garden)[0].value["createdAt"] == "2026-10-16T22:00:00.000Z")
        world.clock.advance(seconds: 60)
        store.trackers[0].value["archivedAt"] = .string(Self.now)
        #expect(store.addListEntry(garden, text: "Late").refusal == .archived)
    }

    @Test func listEdit() async throws {
        let garden = await own(.list, "garden")
        store.addListEntry(garden, text: "Planted garlic", title: "Beds", choice: "Work", images: Self.photos(2))
        let entry = try only(garden)
        world.clock.advance(seconds: 60)
        #expect(store.editListEntry(garden, entry: entry, text: " Planted leeks ") == OkResult(ok: true))
        var want = entry.value
        want["note"] = "Planted leeks"
        #expect(try only(garden).value == want && world.queued.map(\.record) == [want])
        #expect(store.editListEntry(garden, entry: try only(garden), text: "", choice: " ") == OkResult(ok: false))
        #expect(try only(garden).value == want, "an entry says something")
        store.editListEntry(garden, entry: try only(garden), title: "", choice: .some(nil), images: [])
        want["title"] = nil; want["choice"] = nil; want["images"] = nil
        #expect(try only(garden).value == want)
        store.editListEntry(garden, entry: try only(garden), images: Self.photos(5))
        #expect(try only(garden).value["images"]?.arrayValue?.count == 4)
        store.deleteListEntry(garden, entry: entry)
        #expect(entries(garden).isEmpty && world.queuedKeys == ["delete entry/\(entry.rkey)"])
    }

    // MARK: Forms

    private static func cell(_ key: String?, _ value: Int) -> FieldValue {
        FieldValue(raw: ["key": key.map(JSONValue.string) ?? .null, "value": .int(value)])
    }

    /// §5.16 10: a row's figures are its fields, never a value (R15).
    @Test func dataset() async throws {
        let lifts = await own(.dataset, "lifts")
        #expect(store.addRow(lifts, fields: [Self.cell(nil, 3)]) == OkResult(ok: false))
        let result = store.addRow(lifts, fields: [Self.cell("reps", 5), FieldValue(raw: ["value": 3])], note: " Heavy ",
                                  images: Self.photos(5))
        let row = try only(lifts)
        #expect(result == OkResult(ok: true, rkey: row.rkey) && row.part == nil)
        #expect(row.value == ["$type": "app.ethogram.entry", "tracker": .string(lifts.uri), "trackerKind": "dataset",
                              "date": .string(Self.today), "fields": [["key": "reps", "value": 5]], "visibility": "unlisted",
                              "createdAt": .string(Self.now), "note": "Heavy",
                              "images": [["alt": "0"], ["alt": "1"], ["alt": "2"], ["alt": "3"]]])
        #expect(!row.entry.hasValueKey)
        #expect(store.editRow(lifts, entry: row, fields: [Self.cell("reps", 8), Self.cell(nil, 1)]) == OkResult(ok: true))
        #expect(try only(lifts).value["fields"] == [["key": "reps", "value": 8]] && only(lifts).value["note"] == "Heavy")
        #expect(try only(lifts).value["updatedAt"] == nil && only(lifts).value["images"] == row.value["images"])
        store.editRow(lifts, entry: try only(lifts), note: "")
        #expect(try only(lifts).value["note"] == nil && only(lifts).value["fields"] == [["key": "reps", "value": 8]])
        #expect(try world.queued.map(\.record) == [only(lifts).value])
        store.deleteRow(lifts, entry: row)
        #expect(entries(lifts).isEmpty && world.queuedKeys == ["delete entry/\(row.rkey)"])
    }

    // MARK: Games

    private static func round(_ mine: Int, _ theirs: Int? = nil) -> GameRound {
        var raw: JSONObject = ["fields": [["key": "pts", "value": .int(mine)], ["value": 1]]]
        if let theirs { raw["oppFields"] = [["key": "pts", "value": .int(theirs)]] }
        return GameRound(raw: raw)
    }

    /// A match from its start to a correction the next day: one record.
    @Test func match() async throws {
        let darts = await own(.game, "darts", ["format": "versus", "scoring": ["key": "pts", "aggregation": "sum"],
                                               "roundFields": [["key": "pts"]]])
        let result = store.startGameSession(darts, opponent: " Rowan ")
        let started = try only(darts)
        #expect(result == OkResult(ok: true, rkey: started.rkey))
        #expect(started.value == ["$type": "app.ethogram.entry", "tracker": .string(darts.uri), "trackerKind": "game",
                                  "date": .string(Self.today), "rounds": [], "startedAt": .string(Self.now),
                                  "visibility": "unlisted", "createdAt": .string(Self.now), "opponent": "Rowan"])
        // Every write starts from the store's own copy, never a stale one.
        #expect(store.addGameRound(darts, session: started, round: Self.round(60, 45)).ok)
        store.addGameRound(darts, session: started, round: Self.round(100))
        store.addGameRound(darts, session: started, round: Self.round(20, 100))
        #expect(try only(darts).value["rounds"] == [
            ["index": 0, "fields": [["key": "pts", "value": 60]], "oppFields": [["key": "pts", "value": 45]]],
            ["index": 1, "fields": [["key": "pts", "value": 100]]],
            ["index": 2, "fields": [["key": "pts", "value": 20]], "oppFields": [["key": "pts", "value": 100]]],
        ])
        #expect(try only(darts).entry.value == 180 && only(darts).value["endedAt"] == nil)
        store.deleteGameRound(darts, session: started, index: 1)
        #expect(try only(darts).entry.value == 80 && only(darts).entry.rounds?.map(\.index) == [0, 1])
        store.editGameRound(darts, session: started, index: 9, round: Self.round(1))
        world.clock.advance(seconds: 600)
        #expect(store.endGameSession(darts, session: started) == OkResult(ok: true))
        #expect(try only(darts).entry.result == .loss && only(darts).value["endedAt"] == "2026-10-18T19:30:00.000Z")

        // A finished match's rounds corrected: its result follows.
        store.editGameRound(darts, session: started, index: 0, round: Self.round(180, 45))
        #expect(try only(darts).entry.value == 200 && only(darts).entry.result == .win)
        store.setGameResult(darts, session: started, result: .draw)
        store.setGameOpponent(darts, session: started, opponent: " Alex ")
        #expect(try only(darts).entry.result == .draw && only(darts).value["opponent"] == "Alex")
        store.setGameResult(darts, session: started, result: nil)
        store.setGameOpponent(darts, session: started, opponent: "  ")
        #expect(try only(darts).value["result"] == nil && only(darts).value["opponent"] == nil)
        #expect(try only(darts).value["endedAt"] == "2026-10-18T19:30:00.000Z" && world.queued.map(\.record) == [only(darts).value])

        store.cancelGameSession(darts, session: started)
        #expect(entries(darts).isEmpty && world.queuedKeys == ["delete entry/\(started.rkey)"])
        #expect(store.addGameRound(darts, session: started, round: Self.round(1)) == OkResult(ok: false))
        #expect(store.endGameSession(darts, session: started) == OkResult(ok: false))
        #expect(store.setGameResult(darts, session: started, result: .win) == OkResult(ok: false))
    }

    /// A match logged after it was played.
    @Test func pastMatch() async throws {
        let darts = await own(.game, "darts", ["format": "solo", "scoring": ["key": "pts", "aggregation": "sum"],
                                               "roundFields": [["key": "pts"]]])
        let result = store.logGameSession(darts, rounds: [Self.round(60), Self.round(81)], opponent: "", result: .win, date: "2026-10-10")
        let match = try only(darts)
        #expect(result == OkResult(ok: true, rkey: match.rkey) && match.entry.value == 141 && match.entry.result == .win)
        #expect(match.entry.date == "2026-10-10" && match.value["startedAt"] == .string(Self.now) && match.value["endedAt"] == .string(Self.now))
        #expect(match.entry.rounds?.map(\.index) == [0, 1] && match.value["opponent"] == nil)
        store.logGameSession(darts, rounds: [])
        #expect(entries(darts)[1].value["value"] == nil && entries(darts)[1].value["result"] == nil)
        store.trackers[0].value["archivedAt"] = .string(Self.now)
        #expect(store.startGameSession(darts).refusal == .archived && store.logGameSession(darts, rounds: []).refusal == .archived)
    }

    // MARK: Undo and visibility

    /// §5.16 11.
    @Test func restore() async throws {
        let garden = await own(.list, "garden")
        store.addListEntry(garden, text: "Planted garlic")
        let entry = try only(garden)
        world.clock.advance(seconds: 60)
        store.addListEntry(garden, text: "Watered")
        store.deleteListEntry(garden, entry: entry)
        #expect(entries(garden).count == 1)
        store.restoreEntry(garden, entry: entry)
        #expect(entries(garden).map(\.value["note"]) == ["Planted garlic", "Watered"])
        let op = try #require(world.queued.first { $0.rkey == entry.rkey })
        #expect(op.type == .put && op.record == entry.value && world.queued.count == 2)
        // Back already, or nothing to put back.
        store.restoreEntry(garden, entry: entry)
        store.restoreEntry(garden, entry: V.row("entry", ""))
        store.restoreEntry(garden, entry: V.row("entry", "empty"))
        #expect(entries(garden).count == 2)
    }

    /// Logged out of order, then one deleted and put back: still by its day,
    /// as a load orders them.
    @Test(arguments: [Substrate.list, .dataset])
    func restoredToItsDay(_ substrate: Substrate) async throws {
        let t = await own(substrate, "garden", ["fields": [["key": "n", "label": "N", "type": "number"]]])
        for date in ["2026-10-18", "2026-10-15", "2026-10-17"] {
            if substrate == .list { store.addListEntry(t, text: date, date: date) } else {
                store.addRow(t, fields: [FieldValue(raw: ["key": "n", "value": 1])], date: date)
            }
            world.clock.advance(seconds: 60)
        }
        let days: [JSONValue?] = ["2026-10-15", "2026-10-17", "2026-10-18"]
        #expect(entries(t).map { $0.value["date"] } == days)
        let gone = entries(t)[1]
        if substrate == .list { store.deleteListEntry(t, entry: gone) } else { store.deleteRow(t, entry: gone) }
        store.restoreEntry(t, entry: gone)
        #expect(entries(t).map { $0.value["date"] } == days)
    }

    @Test func visibility() async throws {
        let garden = await own(.list, "garden", ["visibility": "public"])
        store.addListEntry(garden, text: "Planted garlic")
        let entry = try only(garden)
        await world.flush()
        #expect(store.setEntryVisibility(garden, entry: entry, visibility: .public) == OkResult(ok: true))
        #expect(world.queued.isEmpty, "it is already")
        #expect(store.setEntryVisibility(garden, entry: entry, visibility: .unlisted) == OkResult(ok: true))
        var want = entry.value
        want["visibility"] = "unlisted"
        #expect(try only(garden).value == want && world.queued.map(\.record) == [want])
        #expect(store.setEntryVisibility(garden, entry: V.row("entry", ""), visibility: .public) == OkResult(ok: false))
    }

    // MARK: A form's private columns

    private static let ride: JSONObject = ["fields": [["key": "km", "label": "Distance"],
                                                      ["key": "hr", "label": "Heart rate", "visibility": "private"]]]

    /// A row is two records, joined on this device, both queued at once, the
    /// part after its entry.
    @Test func splitRow() async throws {
        world.allowSpaces()
        let ride = await own(.dataset, "ride", Self.ride)
        let rkey = try #require(store.addRow(ride, fields: [Self.cell("km", 40), Self.cell("hr", 141)]).rkey)
        let row = try only(ride)
        #expect(row.value["fields"] == [["key": "km", "value": 40], ["key": "hr", "value": 141]])
        #expect(row.part?.value == ["$type": "app.ethogram.entryPart", "entry": .string(V.uri("entry", rkey)),
                                    "tracker": .string(ride.uri), "fields": [["key": "hr", "value": 141]], "createdAt": .string(Self.now)])
        #expect(store.entryParts.map(\.uri) == [V.uri(in: V.personal, "entryPart", rkey)] && store.entryParts[0].value == row.part?.value)
        var ops = world.queued
        #expect(world.queuedKeys == ["put entry/\(rkey)", "put entryPart/\(rkey)"])
        #expect(ops[0].space == nil && ops[0].record?["fields"] == [["key": "km", "value": 40]])
        #expect(ops[1].space == V.personal && ops[1].ts == ops[0].ts + 1)

        // The note alone, then who sees it: the part stays as it is, and what
        // is put is the public record.
        world.clock.advance(seconds: 60)
        #expect(store.editRow(ride, entry: row, note: "Windy").ok && store.setEntryVisibility(ride, entry: row, visibility: .public).ok)
        #expect(try only(ride).part == row.part && only(ride).value["fields"] == row.value["fields"])
        #expect(try only(ride).value["visibility"] == "public" && only(ride).value["note"] == "Windy")
        ops = world.queued
        #expect(ops.first { $0.space == nil }?.record?["fields"] == [["key": "km", "value": 40]])

        // Its private value changed, then taken out.
        store.editRow(ride, entry: try only(ride), fields: [Self.cell("km", 41), Self.cell("hr", 150)])
        #expect(try only(ride).part?.value["fields"] == [["key": "hr", "value": 150]])
        #expect(store.entryParts[0].value["createdAt"] == .string(Self.now) && store.entryParts[0].value["updatedAt"] == "2026-10-18T19:21:00.000Z")
        store.editRow(ride, entry: try only(ride), fields: [Self.cell("km", 41)])
        #expect(try only(ride).part == nil && only(ride).value["fields"] == [["key": "km", "value": 41]] && store.entryParts.isEmpty)
        #expect(Set(world.queuedKeys) == ["put entry/\(rkey)", "delete entryPart/\(rkey)"] && world.messages.isEmpty)
    }

    /// An Undo puts back both records as they were stored.
    @Test func splitRowUndone() async throws {
        world.allowSpaces()
        let ride = await own(.dataset, "ride", Self.ride)
        store.addRow(ride, fields: [Self.cell("km", 40), Self.cell("hr", 141)])
        let row = try only(ride)
        store.deleteRow(ride, entry: row)
        #expect(entries(ride).isEmpty && store.entryParts.isEmpty && world.queued.allSatisfy { $0.type == .delete } && world.queued.count == 2)
        // A screen that kept only the public half still gets the whole row back.
        store.restoreEntry(ride, entry: try #require(FieldPrivacy.publicRow(row)))
        #expect(try only(ride) == row && store.entryParts.map(\.value) == [row.part?.value])
        #expect(world.queued.allSatisfy { $0.type == .put } && world.queued.first { $0.space != nil }?.record == row.part?.value)
        #expect(world.queued.first { $0.space == nil }?.record?["fields"] == [["key": "km", "value": 40]])
    }

    /// Where the part can't be written a private value is never put in the
    /// entry: it isn't saved, and a toast names it.
    @Test func noPrivateSpace() async throws {
        let ride = await own(.dataset, "ride", Self.ride)
        let words = "Heart rate wasn’t saved: it’s kept in your private space, which isn’t available here."
        #expect(store.addRow(ride, fields: [Self.cell("hr", 141)]) == OkResult(ok: false, refusal: .unsavedPrivate(words)))
        #expect(entries(ride).isEmpty && world.messages == [words])
        // The rest of a row is saved, and the toast that is up says it once.
        #expect(store.addRow(ride, fields: [Self.cell("km", 40), Self.cell("hr", 141)]).refusal == nil)
        let row = try only(ride)
        #expect(row.value["fields"] == [["key": "km", "value": 40]] && row.part == nil && world.messages == [words])
        #expect(store.editRow(ride, entry: row, fields: [Self.cell("km", 42), Self.cell("hr", 150)]).ok)
        #expect(try only(ride).value["fields"] == [["key": "km", "value": 42]] && world.messages == [words])
        #expect(world.queuedKeys == ["put entry/\(row.rkey)"])
    }
}
