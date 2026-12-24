// What the widgets read (docs/ios/port/00-conventions.md §3.17, C-85;
// 21-appintents-siri.md §3.5, §10.3): the web's sample account as one file,
// and no figure in it that shows only in the app.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct WidgetSnapshotTests {
    typealias V = StoreVectors

    let world: StoreWorld
    let device: HealthDeviceStore
    let overlay = HealthOverlay(cacheURL: nil, timers: ManualStoreTimers())
    var store: TrackerStore { world.store }

    init() {
        let device = HealthDeviceStore(file: nil, log: .silent)
        self.device = device
        world = StoreWorld(health: { [overlay] _ in
            StoreHealth(source: FakeHealth(), device: device, overlay: overlay, ledger: HealthWorkoutLedgerStore(file: nil, log: .silent),
                        flags: HealthCase.flags)
        })
    }

    /// Alex's account, signed in and read.
    private func alex(_ variant: String = "artboard") async throws -> PreviewAccount {
        let account = try PreviewAccount(variant)
        world.host.add(account.state, did: account.did)
        await world.signIn(account.did)
        return account
    }

    private var now: Date { world.clock.now() }

    // MARK: The account

    @Test func theSampleAccount() async throws {
        let account = try await alex()
        let snapshot = store.widgetSnapshot(now: now)
        #expect(snapshot.did == account.did && snapshot.writtenAt == "2026-10-18T19:20:00.000Z" && snapshot.version == 1)
        #expect(snapshot.trackers.map(\.id) == store.trackers.filter { !$0.tracker.isArchived }.map(\.uri))
        // Home's own figures.
        let home = HomeModel.todayTrackers(trackers: store.trackers, entriesByTracker: store.entriesByTracker, config: store.checkins?.checkins,
                                           now: now, cal: world.clock.cal) { _ in nil }
        #expect(snapshot.today.done == home.done.count && snapshot.today.total == home.all.count && home.all.count > 0)
        #expect(snapshot.today.remaining.map(\.id) == home.todo.map(\.uri))
        #expect(Set(snapshot.today.remaining.map(\.id)).isDisjoint(with: snapshot.doneToday))
        let next = try #require(store.nextCheckin(now: now, health: [:]))
        #expect(snapshot.nextCheckin?.id == next.checkin.id && snapshot.nextCheckin?.line == next.text && snapshot.nextCheckin?.name == next.name)
        #expect(snapshot.checkins.map(\.id) == (store.checkins?.checkins.checkins ?? []).compactMap(\.id))
        #expect(snapshot.checkins.allSatisfy { $0.trackerCount > 0 })
        #expect(snapshot.challenge == nil)
    }

    /// The same store is the same bytes, and they read back.
    @Test func theFile() async throws {
        _ = try await alex("areas")
        let snapshot = store.widgetSnapshot(now: now)
        let data = try snapshot.encoded()
        #expect(try data == store.widgetSnapshot(now: now).encoded())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widget-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(WidgetSnapshotReader(url: url).read() == nil && WidgetSnapshotReader(url: nil).read() == nil)
        try data.write(to: url)
        #expect(WidgetSnapshotReader(url: url).read() == snapshot)
        #expect(!snapshot.folders.isEmpty && snapshot.folders.allSatisfy { !$0.name.isEmpty })
        for folder in snapshot.folders {
            let area = try #require(store.folders.first { $0.uri == folder.id })
            #expect(folder.memberIDs == store.areaMembers(of: area).members.filter { $0.kind != .challenge }.map(\.uri))
            #expect(folder.reading == Areas.areaReading(store.areaMembers(of: area)) && !folder.reading.isEmpty)
        }
        var later = snapshot
        later.version = 2
        try later.encoded().write(to: url)
        #expect(WidgetSnapshotReader(url: url).read() == nil)
        try Data("{".utf8).write(to: url)
        #expect(WidgetSnapshotReader(url: url).read() == nil)
    }

    @Test func signedOut() {
        let snapshot = store.widgetSnapshot(now: now)
        #expect(snapshot == WidgetSnapshot(did: nil, writtenAt: "2026-10-18T19:20:00.000Z"))
        #expect(snapshot.today == DayProgressSnapshot(done: 0, total: 0, remaining: []) && snapshot.trackers.isEmpty)
    }

    // MARK: A tracker

    private func add(_ rkey: String, _ value: JSONObject, _ collection: String = "number", space: String? = nil) -> RepoRecord {
        let row = V.row(collection, rkey, space: space, ["name": .string(rkey), "scale": 0, "inputMethod": "value"].merging(value) { $1 })
        store.trackers.append(row)
        return row
    }

    @Test func aTrackerAsAnIntentNamesIt() async {
        await world.signInThenOffline()
        let run = store.trackerSnapshot(add("Run", ["unit": "m", "scale": 3, "dimension": "distance", "color": "brick", "description": "  Slow ones \n"]))
        #expect(run.unit == "km" && run.dimension == "distance" && run.scale == 3 && run.labelID == .brick && run.summary == "Slow ones")
        #expect(run.inputMethod == "value" && run.ratingRange == nil && !run.isConnected && !run.inSpace && !run.figuresInApp)
        let mood = add("Mood", ["inputMethod": "rating", "rating": ["min": 1, "max": 10]])
        #expect(store.trackerSnapshot(mood).ratingRange == 1 ... 10 && store.trackerSnapshot(mood).isMood)
        #expect(!store.trackerSnapshot(add("Mood again", ["inputMethod": "rating"])).isMood)
        #expect(store.trackerSnapshot(add("Odd", ["inputMethod": "rating", "rating": ["min": 9, "max": 1]])).ratingRange == nil)
        #expect(store.trackerSnapshot(add("Glasses", ["unit": "glasses"])).unit == "glasses")
        let work = store.trackerSnapshot(add("Work", ["inputMethod": "clock", "categories": ["Deep", "Calls"]], "time"))
        #expect(work.categories == ["Deep", "Calls"] && work.vocabulary.isEmpty && work.substrate == .time)
        let felt = store.trackerSnapshot(add("Felt", ["inputMethod": "choice", "vocabulary": ["Good", "Bad"]], "list"))
        #expect(felt.vocabulary == ["Good", "Bad"] && felt.categories.isEmpty)
        let swim = store.trackerSnapshot(add("Swim", ["entryMode": "workout", "sport": "swim", "fields": []], "dataset"))
        #expect(swim.entryMode == "workout" && swim.sport == "swim")
        #expect(store.trackerSnapshot(add("Lifts", ["fields": []], "dataset")).entryMode == "generic")
        let own = store.trackerSnapshot(add("Own", [:], space: V.personal)), group = store.trackerSnapshot(add("Crew", [:], space: V.group))
        #expect(own.inSpace && !own.inGroupSpace && group.inSpace && group.inGroupSpace)
        #expect(store.trackerSnapshot(add("Posts", ["connection": ["collection": "app.bsky.feed.post"]])).isConnected)
        #expect(store.trackerSnapshot(add("Old", ["archivedAt": "2026-10-01T00:00:00.000Z"])).isArchived)
        #expect(!store.widgetSnapshot(now: now).trackers.contains { $0.name == "Old" })
    }

    // MARK: Only in the app (C-85)

    /// A type that stays on this device: the tracker is there to be opened,
    /// and says nothing of what it holds.
    @Test func aSensitiveTypeSaysNothing() async throws {
        await world.signInThenOffline()
        let pulse = add("Pulse", ["scale": 0]), steps = add("Steps", ["health": ["metric": "steps", "direction": "read"]])
        store.checkins = V.row("checkins", "self", ["checkins": [["id": "a", "name": "Morning", "trackers": [.string(pulse.uri), .string(steps.uri)],
                                                                  "schedule": ["kind": "anytime"]]]])
        for (tracker, metric) in [(pulse, "restingHeartRate"), (steps, "steps")] {
            device.update(tracker.uri) {
                $0.syncHere = true
                $0.metric = metric
                if tracker.uri == pulse.uri { $0.localLink = ["metric": .string(metric), "direction": "read"] }
            }
            overlay.replace(trackerURI: tracker.uri, entries: [V.row("entry", deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-18"),
                                                                    ["date": "2026-10-18", "value": 5217, "auto": true, "createdAt": "2026-10-18T12:00:00.000Z"])],
                            knownFrom: nil)
        }
        #expect(store.readEntries(for: pulse.uri).count == 1 && store.glanceEntriesByTracker[pulse.uri] == nil)
        #expect(store.glanceEntriesByTracker[steps.uri]?.count == 1)
        let snapshot = store.widgetSnapshot(now: now)
        #expect(snapshot.trackers.map(\.figuresInApp) == [true, false] && snapshot.doneToday == [steps.uri])
        #expect(try String(data: snapshot.encoded(), encoding: .utf8)?.contains("5217") == false)
        #expect(snapshot.trackers.map(\.isConnected) == [true, true])
        // Neither is asked by a check-in: both fill themselves in.
        #expect(snapshot.checkins.map(\.trackerCount) == [0])
    }

    // MARK: Today, and the times to come

    @Test func doneToday() async {
        await world.signInThenOffline()
        let glasses = add("Glasses", ["inputMethod": "counter"]), teeth = add("Teeth", ["inputMethod": "toggle"])
        let floss = add("Floss", ["inputMethod": "toggle"]), quiet = add("Quiet", [:])
        world.log(glasses, 0)
        world.log(teeth, 1)
        world.log(floss, 0)
        world.log(quiet, 3, on: "2026-10-17")
        #expect(store.widgetSnapshot(now: now).doneToday == [glasses.uri, teeth.uri])
    }

    @Test func theNextTimes() async throws {
        await world.signInThenOffline()
        let water = add("Water", [:])
        store.checkins = V.row("checkins", "self", ["checkins": [["id": "a", "name": "Daily", "trackers": [.string(water.uri)],
                                                                  "schedule": ["kind": "times", "count": 2]]]])
        store.device.setSettings("a", times: ["08:00", "20:30"])
        let next = try #require(store.widgetSnapshot(now: now).nextCheckin)
        #expect(next.id == "a" && next.slots.count == WidgetSnapshot.slotLimit)
        #expect(next.slots.first == HomeBench.at("2026-10-18T20:30") && next.slots.dropFirst().first == HomeBench.at("2026-10-19T08:00"))
        // Across the clocks going back it is still half past eight.
        #expect(next.slots.contains(HomeBench.at("2026-10-21T20:30")) && next.slots == next.slots.sorted())
    }

    /// A widget drawn after midnight, before the app has been opened: nothing is
    /// done yet, and what fills itself in was never to do.
    @Test func theDayAfter() async {
        await world.signInThenOffline()
        let teeth = add("Teeth", ["inputMethod": "toggle"]), water = add("Water", ["inputMethod": "counter"])
        _ = add("Posts", ["connection": ["collection": "app.bsky.feed.post"]])
        world.log(teeth, 1)
        let snapshot = store.widgetSnapshot(now: now), cal = world.clock.cal
        #expect(snapshot.isDone(teeth.uri, now: now, cal: cal) && !snapshot.isDone(water.uri, now: now, cal: cal))
        #expect(snapshot.progress(now: now, cal: cal) == snapshot.today && snapshot.today.done == 1)
        let next = HomeBench.at("2026-10-19T00:05")
        #expect(!snapshot.isOfDay(next, cal: cal) && !snapshot.isDone(teeth.uri, now: next, cal: cal))
        let fresh = snapshot.progress(now: next, cal: cal)
        #expect(fresh.done == 0 && Set(fresh.remaining.map(\.id)) == [teeth.uri, water.uri] && fresh.total == 2)
    }
}
