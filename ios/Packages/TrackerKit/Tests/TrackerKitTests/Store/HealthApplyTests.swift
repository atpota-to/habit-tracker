// What the Apple Health sheet settles on, done, and undone (docs/ios/port/
// 25-health-opt-in.md §9.3, §9.5; C-88, C-210): the agreement on disk first, the
// record second, and nothing sent under one that no longer holds.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthApplyTests {
    typealias V = StoreVectors
    static let now = "2026-10-18T19:20:00.000Z"

    let w = HealthWorld()
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    private func plain(_ rkey: String = "steps", _ more: JSONObject = [:]) -> RepoRecord {
        var value: JSONObject = ["$type": "to.atpota.tracker.number", "name": .string(rkey.capitalized), "scale": 0, "inputMethod": "value",
                                 "visibility": "public", "createdAt": "2026-10-01T08:00:00.000Z"]
        value.merge(more) { _, given in given }
        let tracker = V.row("number", rkey, value)
        store.trackers.append(tracker)
        return tracker
    }

    private func choice(_ preset: String, read: Bool = true, save: Bool = false, copies: Bool = false) -> HealthChoice {
        HealthChoice(preset: preset, read: read, save: save, destination: copies ? .tracker : .device, copyPast: false)
    }

    private func link(_ tracker: RepoRecord) -> JSONObject? { store.tracker(byUri: tracker.uri)?.value["health"]?.objectValue }
    private static let asked = HealthReceipt(wordsVersion: 1, requestedRead: ["steps"], requestedAt: now)

    // MARK: Turned on

    @Test func readsOnThisDevice() async {
        await world.signInThenOffline()
        let steps = plain()
        w.health.set("steps", ["2026-10-18": 300, "2026-02-01": 5])
        #expect(store.applyHealth(HealthApply(choice: choice("steps"), linkIn: .record, receiptRequest: Self.asked, limitedFrom: "2026-01-20"), to: steps.uri))
        #expect(link(steps) == ["metric": "steps", "direction": "read", "aggregation": "sum", "linkedAt": .string(Self.now)])
        #expect(w.file.state.trackers[steps.uri]
            == HealthDeviceEntry(syncHere: true, metric: "steps", limitedFrom: "2026-01-20", receipt: Self.asked, history: .from("2025-10-19")))
        w.health.setLimit("steps", "2026-01-20")
        await world.settle()
        // As far back as a year is shown.
        #expect(store.readEntries(for: steps.uri).map { $0.value["date"]?.stringValue } == ["2026-02-01", "2026-10-18"])
        #expect(w.stored(steps).isEmpty && !world.queuedKeys.contains { $0.contains("/entry") || $0.hasPrefix("put entry") })
    }

    @Test func copiesFromToday() async {
        await world.signInThenOffline()
        let steps = plain()
        w.health.set("steps", ["2026-10-18": 300, "2026-10-17": 200])
        let consent = HealthCase.consent(from: "2026-10-18")
        store.applyHealth(HealthApply(choice: choice("steps", copies: true), linkIn: .record, consent: consent), to: steps.uri)
        #expect(link(steps)?["publish"] == true && link(steps)?["publishFrom"] == "2026-10-18")
        #expect(w.device.entry(steps.uri)?.receipt?.copy == consent)
        await world.settle()
        #expect(w.shown(steps) == ["17 = 200 auto", "18 = 300 auto"] && w.queued(steps) == ["18 = 300 auto"])
    }

    /// Not on disk: nothing is turned on, and it says so.
    @Test func notKept() async {
        await world.signInThenOffline()
        let steps = plain()
        w.file.writeFails = true
        #expect(!store.applyHealth(HealthApply(choice: choice("steps", copies: true), linkIn: .record, consent: HealthCase.consent()), to: steps.uri))
        #expect(link(steps) == nil && w.device.state.trackers.isEmpty && world.queued.isEmpty)
        #expect(world.messages == [HealthWords.notKept(.iPhone)])
    }

    /// A type that stays on this device is in no record.
    @Test func aSensitiveType() async {
        await world.signInThenOffline()
        let steps = w.link("cycle", "steps", copiesFrom: "2026-10-01")
        store.applyHealth(HealthApply(choice: choice("restingHeartRate"), linkIn: .device), to: steps.uri)
        #expect(link(steps) == nil)
        let entry = w.device.entry(steps.uri)
        #expect(entry?.metric == "restingHeartRate" && entry?.localLink?["metric"] == "restingHeartRate" && entry?.receipt?.copy == nil)
        #expect(entry?.localLink?["publish"] == nil && entry?.localLink?["direction"] == "read")
        #expect(store.healthLinked(steps.uri)?.source == .device)
    }

    /// Another device's choice stays its own.
    @Test func joinsIn() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", .both, copiesFrom: "2026-10-01", here: false)
        let before = link(steps)
        store.applyHealth(HealthApply(choice: choice("steps"), linkIn: .record, keepsRecord: true, receiptRequest: Self.asked), to: steps.uri)
        #expect(link(steps) == before && !world.queuedKeys.contains("put number/steps"))
        #expect(w.device.entry(steps.uri)?.syncHere == true && w.device.entry(steps.uri)?.receipt?.copy == nil)
        await world.settle()
        #expect(w.queued(steps).isEmpty)
    }

    /// What a newer build wrote in the link, and when it was made, stay.
    @Test func theSameTypeGoesOn() throws {
        let tracker = V.row("number", "steps", ["inputMethod": "value"])
        var held = HealthCase.link("steps", .read, publish: true, from: "2026-10-01", linkedAt: "2026-09-01T00:00:00.000Z")
        held = HealthLink(raw: held.raw.merging(["aggregation": "max", "fromTomorrow": 7]) { $1 })
        func settled(_ choice: HealthChoice, consent: CopyConsent? = nil, over: HealthLink?) -> JSONObject? {
            HealthLink(settling: HealthApply(choice: choice, linkIn: .record, consent: consent), on: tracker, over: over, now: "NOW")?.raw
        }
        // Copying already: its own day stands, whoever agrees here.
        #expect(settled(choice("steps", copies: true), consent: HealthCase.consent(from: "2026-10-18"), over: held) == held.raw)
        // Copying stops: from when is no one's business any more.
        var stopped = held.raw
        stopped["publish"] = false
        stopped["publishFrom"] = nil
        #expect(settled(choice("steps"), over: held) == stopped)
        #expect(settled(choice("steps", copies: true), consent: HealthCase.consent(from: "2026-10-18"), over: HealthLink(raw: stopped))
            == stopped.merging(["publish": true, "publishFrom": "2026-10-18"]) { $1 })
        // Another type is another link.
        #expect(settled(choice("water", save: true), over: held)
            == ["metric": "water", "direction": "both", "aggregation": "sum", "linkedAt": "NOW"])
        #expect(settled(choice("steps", read: false), over: held) == nil)
    }

    // MARK: Turned off

    @Test func stopsCopying() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.entry(steps, "2026-10-02", 4, auto: true)
        w.entry(steps, "2026-10-03", 5)
        w.health.set("steps", ["2026-10-18": 300, "2026-10-17": 200])
        await store.reconcileRecentDays()
        #expect(w.queued(steps).count == 2)
        store.applyHealth(HealthApply(choice: choice("steps"), linkIn: .record, stopCopying: true), to: steps.uri)
        // What was queued isn't sent; what is there stays.
        #expect(w.queued(steps).isEmpty && link(steps)?["publish"] == false && link(steps)?["publishFrom"] == nil)
        #expect(w.device.entry(steps.uri)?.receipt?.copy == nil && w.device.entry(steps.uri)?.syncHere == true)
        #expect(w.shown(steps) == ["02 = 4 auto", "03 = 5", "17 = 200 auto", "18 = 300 auto"])
    }

    @Test func deletesWhatWasCopied() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.entry(steps, "2026-10-02", 4, auto: true)
        w.entry(steps, "2026-10-03", 5)
        w.health.set("steps", ["2026-10-18": 300])
        await store.reconcileRecentDays()
        store.applyHealth(HealthApply(choice: nil, linkIn: .record, stopCopying: true, deleteCopied: true), to: steps.uri)
        await world.settle()
        #expect(link(steps) == nil && w.device.state.trackers.isEmpty && w.overlay.entriesByTracker.isEmpty)
        // The one queued and never sent is deleted too: it may have been sent.
        #expect(w.stored(steps) == ["03 = 5"] && w.queued(steps) == ["- 02", "- 18"])
    }

    /// Unlinked with what it saved, one of them only just.
    @Test func takesOutWhatWasSaved() async {
        await world.signInThenOffline()
        let water = w.link("water", "water", .write)
        w.entry(water, "2026-10-17", 100)
        store.saveRecentToHealth()
        await world.settle()
        store.logNumber(water, value: 200)
        store.applyHealth(HealthApply(choice: nil, linkIn: .record, removeSaved: true), to: water.uri)
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty && w.stored(water) == ["17 = 100", "18 = 200"])
        #expect(world.messages == [JSText.trim(HealthWords.removedSamples(1, locale: Units.enUS))])
        world.dismissToasts()
        // Locked: it says that it couldn't, and nothing else goes back.
        let again = w.link("tea", "water", .write)
        store.logNumber(again, value: 1)
        await world.settle()
        w.health.setLocked(true)
        store.applyHealth(HealthApply(choice: nil, linkIn: .record, removeSaved: true), to: again.uri)
        await world.settle()
        #expect(world.messages == [HealthWords.removeFailed] && link(again) == nil)
    }

    /// A tracker of another account, or none, is nobody's to change.
    @Test func nobody() {
        #expect(!store.applyHealth(HealthApply(choice: choice("steps"), linkIn: .record), to: "at://did:plc:me/to.atpota.tracker.number/x"))
    }

    // MARK: The drain asks again (C-210)

    /// Copies queued, then the owner changes their mind on another device, in
    /// the file, or in the record.
    @Test(arguments: ["unlinked", "stopped", "off", "archived", "consent"])
    func dropsWhatNoLongerHolds(_ how: String) async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        await store.reconcileRecentDays()
        store.logNumber(world.create(.number, "other"), value: 3)
        #expect(w.queued(steps) == ["18 = 300 auto"])
        let i = store.trackers.firstIndex { $0.uri == steps.uri }!
        switch how {
        case "unlinked": store.trackers[i].value["health"] = nil
        case "stopped": store.trackers[i].value["health"] = .object(HealthCase.link("steps", .read, publish: false).raw)
        case "off": w.device.update(steps.uri) { $0.syncHere = false }
        case "archived": store.trackers[i].value["archivedAt"] = "2026-10-18T00:00:00.000Z"
        default: w.device.update(steps.uri) { $0.receipt?.copy = nil }
        }
        world.host.put(store.trackers[i].value, did: V.me, collection: steps.collection, rkey: steps.rkey)
        world.network.isOnline = true
        world.sync.set(online: true)
        world.services.forgetCalls()
        await world.flush()
        let sent = world.services.calls.filter { $0.puts(.entry) }.compactMap { $0.record?["tracker"]?.stringValue }
        #expect(sent == [V.uri("number", "other")] && world.queued.isEmpty)
        // And what is there is read again.
        #expect(!w.stored(steps).contains("18 = 300 auto"))
    }

    @Test func sendsWhatStillHolds() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        await store.reconcileRecentDays()
        world.network.isOnline = true
        world.sync.set(online: true)
        await world.flush()
        #expect(world.queued.isEmpty && world.host.records(did: V.me, collection: "\(V.ns).entry").count == 1 && w.stored(steps) == ["18 = 300 auto"])
    }

    /// Launched again with copies queued, and no tracker read yet: they wait
    /// for the load, and go once it says they may.
    @Test func waitsForItsTracker() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        await store.reconcileRecentDays()

        let next = HealthWorld(w, launch: 1)
        try? FileManager.default.removeItem(at: next.world.device.files.root)
        next.world.services.forgetCalls()
        let gate = next.world.services.hold { $0.reads(.number) }
        next.store.initialize(did: StoreWorld.me, handle: "me.test")
        await next.world.settle()
        await next.store.flush()
        await next.world.settle()
        #expect(!next.world.services.calls.contains { $0.puts(.entry) } && next.world.queued.count == 1)
        gate.open()
        await next.world.settle()
        next.world.timers.advance(by: .seconds(5))
        await next.world.settle()
        #expect(next.world.queued.isEmpty && next.stored(steps) == ["18 = 300 auto"])
    }

    /// And when the load says the tracker is gone, so are they.
    @Test func dropsForATrackerThatIsGone() async {
        await world.signInThenOffline()
        let steps = w.link("steps", "steps", copiesFrom: "2026-10-01")
        w.health.set("steps", ["2026-10-18": 300])
        await store.reconcileRecentDays()
        world.host.remove(did: V.me, collection: steps.collection, rkey: steps.rkey)
        let next = HealthWorld(w, launch: 1)
        try? FileManager.default.removeItem(at: next.world.device.files.root)
        await next.world.signIn()
        next.world.timers.advance(by: .seconds(5))
        await next.world.settle()
        #expect(next.world.queued.isEmpty && next.world.host.records(did: V.me, collection: "\(V.ns).entry").isEmpty)
    }

    /// Another connection's `auto` figures are none of this.
    @Test func leavesOtherConnectionsAlone() async {
        await world.signInThenOffline()
        let posts = plain("posts", ["connection": ["collection": "app.bsky.feed.post", "connectedAt": "2026-10-01T00:00:00.000Z"]])
        let row = w.entry(posts, "2026-10-18", 4, auto: true)
        store.enqueuePut(.entry, row.rkey, row.value)
        #expect(world.queued.compactMap(store.healthHold).isEmpty)
    }
}
