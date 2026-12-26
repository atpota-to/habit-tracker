// Apple Health's figures over the store (docs/ios/port/25-health-opt-in.md §9.5,
// §9.6; 20-healthkit.md §7.2, §7.3, §11): shown here always, written to the
// tracker only where it was agreed, and never taken away on no evidence.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthPassTests {
    let w = HealthWorld()
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    /// Signed in, whole, and off the network from here on.
    private func start() async {
        await world.signInThenOffline()
    }

    private func pass() async {
        await store.reconcileRecentDays()
        await world.settle()
    }

    // MARK: On this device only (step 1)

    @Test func showsAndNeverQueues() async {
        await start()
        let steps = w.link("steps", "steps")
        w.health.set("steps", ["2026-10-18": 8200.4, "2026-10-17": 0, "2026-10-16": 10_050])
        await pass()
        #expect(w.shown(steps) == ["16 = 10050 auto", "18 = 8200 auto"])
        #expect(w.stored(steps).isEmpty && world.queued.isEmpty)
        #expect(store.snapshot.slices.entriesByTracker[steps.uri] == nil, "never in the account's file")
        // The last days, then the newest year of its range.
        #expect(w.health.takeAsked() == ["days steps 2026-10-12 7", "days steps 2025-10-19 365"])
        let row = store.readEntries(for: steps.uri)[1]
        #expect(row.rkey == deterministicEntryRkey(trackerUri: steps.uri, date: "2026-10-18"))
        #expect(row.value["visibility"] == "unlisted" && row.value["createdAt"] == "2026-10-18T12:00:00.000Z")
        #expect(row.uri == "at://did:plc:me/to.atpota.tracker.entry/\(row.rkey)")
    }

    @Test func asksNothingItMayNot() async {
        await start()
        w.link("elsewhere", "steps", here: false)
        w.link("saves", "bodyMass", .write)
        w.link("archived", "steps", value: ["archivedAt": "2026-10-02T00:00:00.000Z"])
        w.link("unknown", "somethingNew")
        await pass()
        #expect(w.health.takeAsked().filter { !$0.hasPrefix("saved") }.isEmpty)
        w.link("steps", "steps")
        w.health.setAvailable(false)
        await pass()
        #expect(w.health.takeAsked().isEmpty)
    }

    /// Signed out nothing runs, even for a wake that still comes.
    @Test func signedOutReadsNothing() async {
        w.link("steps", "steps")
        await pass()
        await store.healthChanged(["steps"], days: ["2026-10-18"])
        #expect(w.health.takeAsked().isEmpty && w.overlay.entriesByTracker.isEmpty)
    }

    /// A question that isn't answered changes nothing.
    @Test func aLockedPhoneChangesNothing() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 100])
        await pass()
        let queued = world.queued
        w.health.set("steps", [:])
        w.health.setLocked(true)
        await store.healthChanged(["steps"], days: ["2026-10-18"])
        #expect(w.shown(steps) == ["18 = 100 auto"] && world.queued == queued)
    }

    /// The year a tracker is first read, asked while the phone was locked: the
    /// next pass that can asks for it, not for the last days alone.
    @Test func whatALockedPhoneMissedIsAskedForAgain() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300, "2026-10-02": 20, "2026-02-01": 5])
        w.health.setLocked(true)
        await store.syncHealth(steps.uri, HealthDue(days: store.healthDays(365)))
        #expect(await !store.healthChanged(["steps"], days: ["2026-10-02"]), "not read, so to be said again")
        #expect(w.health.takeAsked().count == 2 && w.shown(steps).isEmpty)
        w.health.setLocked(false)
        await pass()
        // What missed was for copying; the job's own year is only shown.
        #expect(w.health.takeAsked() == ["days steps 2025-10-19 365", "days steps 2025-10-19 365"])
        #expect(w.shown(steps) == ["01 = 5 auto", "02 = 20 auto", "18 = 300 auto"])
        #expect(w.queued(steps) == ["02 = 20 auto", "18 = 300 auto"])
        // Once.
        #expect(await store.healthChanged(["steps"], days: ["2026-10-18"]))
        #expect(w.health.takeAsked() == ["days steps 2026-10-18 1"])
    }

    /// A day seen to change is still known to have when it is read later: one
    /// with nothing left in it goes.
    @Test func aDeletedDayMissedGoesLater() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.entry(steps, "2026-10-05", 10, auto: true)
        w.health.setLocked(true)
        await store.healthChanged(["steps"], days: ["2026-10-05"])
        w.health.setLocked(false)
        await pass()
        #expect(w.stored(steps).isEmpty && w.queued(steps) == ["- 05"])
    }

    /// Siri says a streak from what may be read without unlocking (25 §3.6).
    @Test func aStreakSaidAloudLeavesOutWhatStaysHere() async {
        await start()
        let goal: JSONObject = ["goal": ["type": "streak"]]
        let steps = w.link("steps", "steps", value: goal), pulse = w.link("pulse", "restingHeartRate", value: goal)
        w.health.set("steps", ["2026-10-18": 8200])
        w.health.set("restingHeartRate", ["2026-10-18": 52])
        await pass()
        #expect(w.shown(pulse) == ["18 = 52 auto"])
        #expect(store.streakReading(of: steps, now: world.clock.now()).count == 1)
        #expect(store.streakReading(of: pulse, now: world.clock.now()).count == 0)
    }

    // MARK: Copied (step 2)

    @Test func copiesFromTheDayAgreed() async throws {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-17")
        w.health.set("steps", ["2026-10-18": 300, "2026-10-17": 200, "2026-10-16": 100])
        await pass()
        #expect(w.shown(steps) == ["16 = 100 auto", "17 = 200 auto", "18 = 300 auto"])
        #expect(w.stored(steps) == ["17 = 200 auto", "18 = 300 auto"])
        #expect(w.queued(steps) == ["17 = 200 auto", "18 = 300 auto"])
        let put = try #require(world.queued.first?.record)
        #expect(put["visibility"] == "unlisted" && put["trackerKind"] == "number", "the tracker is public")

        // The same again writes nothing; a figure that grew writes its day.
        let ops = world.queued
        await pass()
        #expect(world.queued == ops)
        w.health.set("steps", "2026-10-17", 250)
        await store.healthChanged(["steps"], days: ["2026-10-17"])
        #expect(w.queued(steps) == ["17 = 250 auto", "18 = 300 auto"])
        #expect(world.messages.isEmpty)
    }

    /// Who agreed to nothing here has nothing copied from here.
    @Test func copiesNothingUnagreed() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.device.update(steps.uri) { $0.receipt?.copy = nil }
        w.health.set("steps", ["2026-10-18": 300])
        await pass()
        #expect(w.shown(steps) == ["18 = 300 auto"] && world.queued.isEmpty)
    }

    /// A type that stays on this device, whatever the record says.
    @Test func aSensitiveTypeIsNeverCopied() async {
        await start()
        let pulse = w.link("pulse", "restingHeartRate", copiesFrom: "2026-10-01")
        w.health.set("restingHeartRate", ["2026-10-18": 52])
        await pass()
        #expect(w.shown(pulse) == ["18 = 52 auto"] && world.queued.isEmpty)
        #expect(store.glanceEntriesByTracker[pulse.uri] == nil)
    }

    @Test func aDayByHandStands() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.entry(steps, "2026-10-17", 5)
        w.entry(steps, "2026-10-16", 90, auto: true)
        w.health.set("steps", ["2026-10-17": 200, "2026-10-16": 100])
        await pass()
        #expect(w.shown(steps) == ["16 = 100 auto", "17 = 5"] && w.queued(steps) == ["16 = 100 auto"])
    }

    // MARK: Taken away

    /// A sample of another app's says only that it is gone: the last days are
    /// read again, and the one it was in loses it.
    @Test func aSampleDeletedOfADaysFigure() async {
        await start()
        let steps = w.link("steps", "steps")
        w.health.set("steps", ["2026-10-17": 200, "2026-10-18": 300])
        await pass()
        w.health.set("steps", ["2026-10-17": 150, "2026-10-18": 300])
        await store.healthChanged(["steps"], days: [])
        #expect(w.shown(steps) == ["17 = 200 auto", "18 = 300 auto"])
        await store.healthChanged(["steps"], days: [], deleted: ["A"])
        #expect(w.shown(steps) == ["17 = 150 auto", "18 = 300 auto"])
    }

    @Test func aDayGoesOnlyOnEvidence() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        for day in ["2026-10-15", "2026-10-16", "2026-10-17"] { w.entry(steps, day, 10, auto: true) }
        // Nothing at all comes back: it may only be that nothing is shared.
        await pass()
        #expect(w.stored(steps).count == 3 && world.queued.isEmpty)
        // Other days do: the one without is gone.
        w.health.set("steps", ["2026-10-15": 10, "2026-10-16": 10])
        await pass()
        #expect(w.stored(steps) == ["15 = 10 auto", "16 = 10 auto"] && w.queued(steps) == ["- 17"])
        // The last of its samples was seen to go.
        w.health.set("steps", [:])
        await store.healthChanged(["steps"], days: ["2026-10-16"])
        #expect(w.stored(steps) == ["15 = 10 auto"] && w.queued(steps) == ["- 16", "- 17"])
    }

    /// A day before what is shared is neither asked for nor deleted.
    @Test func aLimitedHistory() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.entry(steps, "2026-10-14", 10, auto: true)
        w.health.setLimit("steps", "2026-10-16")
        w.health.set("steps", ["2026-10-16": 20, "2026-10-14": 3])
        await pass()
        #expect(w.device.entry(steps.uri)?.limitedFrom == "2026-10-16" && w.overlay.knownFrom[steps.uri] == "2026-10-16")
        #expect(w.health.takeAsked().contains("days steps 2026-10-16 3"))
        #expect(w.shown(steps) == ["14 = 10 auto", "16 = 20 auto"])
        await store.healthChanged(["steps"], days: ["2026-10-14"])
        #expect(w.stored(steps) == ["14 = 10 auto", "16 = 20 auto"])
        // Opened up again in Settings.
        w.health.setLimit("steps", nil)
        await pass()
        #expect(w.device.entry(steps.uri)?.limitedFrom == nil && w.shown(steps).first == "14 = 3 auto")
    }

    // MARK: Today

    @Test func todayIsCopiedNowAndThen() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 100])
        await store.healthChanged(["steps"], days: ["2026-10-18"])
        #expect(w.queued(steps) == ["18 = 100 auto"])
        w.health.set("steps", ["2026-10-18": 150, "2026-10-17": 9])
        await store.healthChanged(["steps"], days: ["2026-10-18", "2026-10-17"])
        // Shown at once, and copied later; an earlier day goes now.
        #expect(w.shown(steps) == ["17 = 9 auto", "18 = 150 auto"] && w.queued(steps) == ["17 = 9 auto", "18 = 100 auto"])
        w.health.set("steps", "2026-10-18", 160)
        world.timers.advance(by: .seconds(14 * 60))
        await world.settle()
        #expect(w.queued(steps).last == "18 = 100 auto")
        world.timers.advance(by: .seconds(61))
        await world.settle()
        #expect(w.queued(steps).last == "18 = 160 auto")
        // In front of the person it goes at once.
        w.health.set("steps", "2026-10-18", 170)
        await pass()
        #expect(w.queued(steps).last == "18 = 170 auto")
    }

    // MARK: After the load (rule 9)

    @Test func waitsForTheLoad() async {
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.entry(steps, "2026-10-05", 7)
        w.health.set("steps", ["2026-10-05": 70, "2026-10-18": 300])
        let gate = world.services.hold { $0.reads(.entry) }
        store.initialize(did: StoreWorld.me, handle: "me.test")
        await world.settle()
        // As the last launch's snapshot would have it.
        store.trackers = [steps]
        store.entriesByTracker = [:]
        #expect(await !store.healthChanged(["steps"], days: ["2026-10-05", "2026-10-18"]), "not copied yet")
        #expect(w.shown(steps) == ["05 = 70 auto", "18 = 300 auto"])
        #expect(world.queued.isEmpty && store.loadedAt == nil)
        world.services.fail { $0.kind == .put ? StoreWorld.error(503) : nil }
        gate.open()
        await world.settle()
        // The day by hand was only not read yet.
        #expect(store.loadedAt != nil && w.shown(steps) == ["05 = 7", "18 = 300 auto"])
        #expect(w.queued(steps) == ["18 = 300 auto"])
    }

    /// A private space may not give its entries when the rest comes back: one
    /// logged by hand there, not known here, isn't written over.
    @Test func waitsForASpacesEntries() async {
        let (uri, rkey) = w.linkInSpace("steps", "steps", copiesFrom: "2026-10-01", day: "2026-10-17", 5)
        w.health.set("steps", ["2026-10-17": 70, "2026-10-18": 300])
        world.services.fail { $0.space != nil && $0.reads(.entry) ? StoreWorld.error(503) : nil }
        await world.signIn()
        await world.settle()
        #expect(store.loadedAt != nil && store.tracker(byUri: uri) != nil && store.readEntries(for: uri).count == 2)
        #expect(await !store.healthChanged(["steps"], days: ["2026-10-18"]))
        await world.flush()
        #expect(world.host.record(did: StoreWorld.me, collection: TrackerCollection.entry.nsid, rkey: rkey, space: StoreVectors.personal)?.value["value"] == 5)
        #expect(store.entries(for: uri).isEmpty && world.queued.isEmpty)
        // Read whole: the day by hand is known, and the other is copied.
        world.services.fail { _ in nil }
        await store.load()
        await world.settle()
        await world.flush()
        #expect(store.entries(for: uri).map { $0.value["value"] } == [5, 300])
    }

    // MARK: What changes meanwhile

    @Test func aTrackerDeletedMeanwhile() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        let gate = w.health.hold()
        Task { await store.healthChanged(["steps"], days: ["2026-10-18"]) }
        await world.settle()
        await store.deleteTracker(steps)
        gate.open()
        await world.settle()
        #expect(w.queued(steps).isEmpty && w.overlay.entriesByTracker.isEmpty && w.device.state.trackers.isEmpty)
    }

    /// Its unit changed while it was being read: read again.
    @Test func aTrackerEditedMeanwhile() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        let gate = w.health.hold()
        Task { await store.healthChanged(["steps"], days: ["2026-10-18"]) }
        await world.settle()
        store.updateTracker(steps, ["scale": .set(1)])
        w.health.letGo()
        gate.open()
        await world.settle()
        #expect(w.queued(steps) == ["18 = 3000 auto"])
        #expect(w.health.takeAsked().filter { $0.hasPrefix("days") }.count == 2)
    }

    @Test func anotherAccountMeanwhile() async {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        let gate = w.health.hold()
        Task { await store.healthChanged(["steps"], days: ["2026-10-18"]) }
        await world.settle()
        store.reset()
        store.initialize(did: "did:plc:other", handle: "other.test")
        gate.open()
        await world.settle()
        #expect(world.outbox.ops(for: "did:plc:other").isEmpty && w.queued(steps).isEmpty)
        #expect(w.overlay.entriesByTracker.isEmpty)
    }

    /// Two wakes at once are one pass, then one more.
    @Test func oneAtATime() async {
        await start()
        let steps = w.link("steps", "steps")
        w.health.set("steps", ["2026-10-18": 1, "2026-10-17": 2, "2026-10-16": 3])
        let gate = w.health.hold()
        for day in ["2026-10-18", "2026-10-17", "2026-10-16"] {
            Task { await store.healthChanged(["steps"], days: [day]) }
            await world.settle()
        }
        #expect(w.health.takeAsked() == ["days steps 2026-10-18 1"])
        w.health.letGo()
        gate.open()
        await world.settle()
        // And its range, once.
        #expect(w.health.takeAsked() == ["days steps 2026-10-16 2", "days steps 2025-10-19 365"] && w.shown(steps).count == 3)
    }

    // MARK: The days before (step 7)

    @Test func thePastOnce() async throws {
        await start()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-18", pastFrom: "2026-10-01")
        w.entry(steps, "2026-10-03", 4)
        w.entry(steps, "2026-10-04", 8, auto: true)
        w.health.set("steps", ["2026-09-30": 1, "2026-10-01": 10, "2026-10-03": 30, "2026-10-17": 170, "2026-10-18": 180])
        w.health.setLocked(true)
        await pass()
        #expect(w.device.entry(steps.uri)?.receipt?.copy?.pastCopiedAt == nil && world.queued.isEmpty)
        w.health.setLocked(false)
        await pass()
        // A day that isn't there any more is no reason to delete in the past.
        #expect(w.queued(steps) == ["01 = 10 auto past", "17 = 170 auto past", "18 = 180 auto"])
        #expect(w.stored(steps) == ["01 = 10 auto past", "03 = 4", "04 = 8 auto", "17 = 170 auto past", "18 = 180 auto"])
        // It is done once the host has them.
        #expect(w.device.entry(steps.uri)?.receipt?.copy?.pastCopiedAt == nil)
        world.network.isOnline = true
        world.sync.set(online: true)
        await world.flush()
        store.continueHealthPast()
        await world.settle { store.healthSession.past.task == nil }
        #expect(w.device.entry(steps.uri)?.receipt?.copy?.pastCopiedAt == "2026-10-18T19:20:00.000Z")
        #expect(store.tracker(byUri: steps.uri)?.tracker.health?.backfilledAt == "2026-10-18T19:20:00.000Z")
        // Never again, whatever changed.
        w.health.set("steps", "2026-10-02", 20)
        _ = w.health.takeAsked()
        await pass()
        #expect(w.health.takeAsked() == ["days steps 2026-10-12 7"] && !w.stored(steps).contains("02 = 20 auto past"))
    }

    // MARK: Each apart

    @Test func sessionsComeInBesideYours() async throws {
        await start()
        let mindful = w.link("sit", "mindfulSession", .both, copiesFrom: "2026-10-17", value: ["inputMethod": "clock"], collection: "time")
        func session(_ day: String, _ uuid: String, _ seconds: Int) -> AutoEntryDiff.Derived {
            AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: mindful.uri, uuid: uuid), date: day,
                                  fields: ["value": .int(seconds), "startedAt": .string("\(day)T08:00:00.000Z"),
                                           "endedAt": .string("\(day)T08:10:00.000Z")])
        }
        w.health.setEvents("mindfulSession", [session("2026-10-16", "A", 600), session("2026-10-17", "B", 600)])
        await pass()
        #expect(w.shown(mindful) == ["16 = 600 auto", "17 = 600 auto"] && w.stored(mindful) == ["17 = 600 auto"])
        let put = try #require(world.queued.first)
        #expect(put.record?["trackerKind"] == "time" && put.record?["createdAt"] == "2026-10-17T08:00:00.000Z" && put.origin == "health")

        // One timed here stays, and is saved there; none that came from there is.
        #expect(store.addTimeEntry(mindful, startedAt: "2026-10-18T07:00:00.000Z", endedAt: "2026-10-18T07:05:00.000Z").ok)
        await world.settle()
        #expect(w.shown(mindful) == ["16 = 600 auto", "17 = 600 auto", "18 = 300"])
        #expect(w.health.saved(for: mindful.uri) == ["2026-10-18 = 300"])
        // Deleted in Apple Health.
        w.health.setEvents("mindfulSession", [session("2026-10-16", "A", 600)])
        await store.healthChanged(["mindfulSession"], days: ["2026-10-17"])
        #expect(w.shown(mindful) == ["16 = 600 auto", "18 = 300"])
        // One deleted says only its UUID: the entry it made here says its day.
        w.health.setEvents("mindfulSession", [])
        await store.healthChanged(["mindfulSession"], days: [], deleted: ["A", "someone else's"])
        #expect(w.shown(mindful) == ["18 = 300"])
    }

    /// A reading is a row and a day's flow a line, never a figure for the day.
    @Test func rowsAndLinesAreEntriesOfTheirOwn() async {
        await start()
        let pressure = w.link("pressure", "bloodPressure", value: ["inputMethod": "form"], collection: "dataset")
        let flow = w.link("flow", "menstrualFlow", value: ["inputMethod": "choice"], collection: "list")
        w.health.setEvents("bloodPressure", [AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: pressure.uri, uuid: "A"), date: "2026-10-17", fields: [
            "fields": [["key": "systolic", "value": 121], ["key": "diastolic", "value": 79]],
        ])])
        w.health.setEvents("menstrualFlow", [AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: flow.uri, uuid: "B"), date: "2026-10-18", fields: [
            "value": 1, "choice": "light",
        ])])
        await pass()
        let row = store.readEntries(for: pressure.uri).first?.value
        #expect(row?["value"] == nil && row?["trackerKind"] == "dataset" && row?["fields"]?.arrayValue?.count == 2)
        #expect(store.readEntries(for: flow.uri).first?.value["choice"] == "light" && w.shown(flow) == ["18 = 1 auto"])
        #expect(w.health.takeAsked().allSatisfy { !$0.hasPrefix("days") })
        #expect(w.stored(pressure).isEmpty && w.stored(flow).isEmpty && world.queued.isEmpty)
    }

    // MARK: What is gone

    /// Deleted, or changed to another type, on another device.
    @Test func theOtherDeviceChangedIt() async {
        let steps = w.link("steps", "steps"), gone = w.link("gone", "steps"), kept = w.link("kept", "flightsClimbed")
        w.overlay.replace(trackerURI: steps.uri, entries: [w.entry(steps, "2026-10-10", 5, auto: true)], knownFrom: nil)
        w.overlay.replace(trackerURI: gone.uri, entries: [w.entry(gone, "2026-10-10", 5, auto: true)], knownFrom: nil)
        w.device.update("at://did:plc:other/to.atpota.tracker.number/x") { $0.syncHere = true }
        await world.host.reset(steps, health: HealthCase.link("flightsClimbed", .read))
        world.host.remove(did: StoreWorld.me, collection: gone.collection, rkey: gone.rkey)
        await world.signIn()
        #expect(w.device.entry(steps.uri)?.metric == "flightsClimbed" && w.overlay.entriesByTracker[steps.uri] == nil)
        #expect(w.device.entry(gone.uri) == nil && w.overlay.entriesByTracker[gone.uri] == nil)
        #expect(w.device.entry(kept.uri)?.syncHere == true && w.device.state.trackers.count == 3)
    }

    /// Turned to saving only on another device: nothing is read here any more,
    /// so nothing that was read is kept, as when it is turned off here.
    @Test func theOtherDeviceStoppedTheReading() async {
        let weight = w.link("weight", "bodyMass", .both), still = w.link("still", "bodyMass", .both)
        for tracker in [weight, still] {
            w.overlay.replace(trackerURI: tracker.uri, entries: [w.entry(tracker, "2026-10-10", 5, auto: true)], knownFrom: "2026-10-01")
            w.ledger.copied(["a"], into: tracker.uri)
        }
        w.health.setLocked(true)
        await world.host.reset(weight, health: HealthCase.link("bodyMass", .write))
        await world.signIn()
        #expect(w.overlay.entriesByTracker[weight.uri] == nil && w.overlay.knownFrom[weight.uri] == nil)
        #expect(w.ledger.state.trackers[weight.uri] == nil && w.device.entry(weight.uri)?.syncHere == true)
        #expect(w.overlay.entriesByTracker[still.uri]?.count == 1 && w.ledger.state.trackers[still.uri] != nil)
    }

    // MARK: Signing out (C-47, C-216)

    @Test func anAccountLeaves() async {
        await start()
        let steps = w.link("steps", "steps")
        let other = "at://did:plc:other/to.atpota.tracker.number/x"
        w.device.update(other) { $0.syncHere = true }
        w.overlay.replace(trackerURI: other, entries: [w.entry(steps, "2026-10-10", 5, auto: true)], knownFrom: nil)
        w.ledger.copied(["a"], into: steps.uri)
        w.ledger.copied(["b"], into: other)
        w.health.set("steps", ["2026-10-18": 300])
        await pass()
        store.forgetHealth(did: StoreWorld.me)
        #expect(Array(w.device.state.trackers.keys) == [other] && Array(w.overlay.entriesByTracker.keys) == [other])
        #expect(Array(w.ledger.state.trackers.keys) == [other])
        // The other's data is deleted: none of the three may still be on the
        // disk for it to be said to be gone.
        for file in [w.file, w.ledgerFile] {
            w.ledger.copied(["b"], into: other)
            file.writeFails = true
            #expect(!store.eraseHealth(did: "did:plc:other", isAlone: false))
            file.writeFails = false
        }
        #expect(store.eraseHealth(did: "did:plc:other", isAlone: false))
        #expect(w.device.state.trackers.isEmpty && w.overlay.entriesByTracker.isEmpty && w.ledger.state.trackers.isEmpty)
        for data in [w.file.data, w.ledgerFile.data] { #expect(!String(decoding: data ?? Data(), as: UTF8.self).contains("did:plc:other")) }
    }
}

extension PreviewStoreServices {
    /// A tracker's link, changed on another device.
    func reset(_ tracker: RepoRecord, health: HealthLink) async {
        var value = tracker.value
        value["health"] = .object(health.raw)
        put(value, did: StoreVectors.me, collection: tracker.collection, rkey: tracker.rkey)
    }
}
