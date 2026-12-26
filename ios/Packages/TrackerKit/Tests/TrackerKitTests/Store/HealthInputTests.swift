// Logging by hand on a tracker linked to Apple Health (docs/ios/port/
// 25-health-opt-in.md §9.5 steps 6 and 8; 20-healthkit.md §7.2, §11): what is
// refused, what is typed through, and what is saved there, once.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthInputTests {
    typealias V = StoreVectors
    static let today = HealthWorld.today
    static let refusal = "Steps logs itself from Apple Health"

    let w = HealthWorld()
    var store: TrackerStore { w.store }
    var world: StoreWorld { w.world }

    private func start() async { await world.signInThenOffline() }

    // MARK: Refused

    @Test func filledInTakesNothingByHand() async {
        await start()
        let steps = w.link("steps", "steps")
        #expect(StoreRefusal.logsItself("Steps").message == HealthWords.logsItself("Steps"))
        #expect(store.logNumber(steps, value: 5) == OkResult(ok: false, refusal: .logsItself("Steps")))
        #expect(store.editDay(steps, date: Self.today, value: 5).refusal == .logsItself("Steps"))
        #expect(!store.stepCounter(steps, delta: 1).ok)
        store.clearDay(steps, date: Self.today)
        #expect(world.queued.isEmpty && w.stored(steps).isEmpty)
        #expect(Set(world.messages) == [HealthWords.logsItself("Steps")])
    }

    /// Filled in on another device, and not on this one.
    @Test func filledInElsewhere() async {
        await start()
        let steps = w.link("steps", "steps", .both, here: false)
        #expect(store.logNumber(steps, value: 5).refusal == .logsItself("Steps"))
    }

    @Test func eachSubstrate() async {
        await start()
        let clock = w.link("sit", "mindfulSession", value: ["inputMethod": "clock"], collection: "time")
        let notes = w.link("notes", "mindfulSession", value: ["inputMethod": "note"], collection: "list")
        let form = w.link("form", "sleep", value: ["fields": [["key": "a", "label": "A", "type": "number"]]], collection: "dataset")
        #expect(store.addTimeEntry(clock, startedAt: "2026-10-18T07:00:00.000Z", endedAt: "2026-10-18T07:05:00.000Z").refusal == .logsItself("Sit"))
        #expect(store.startClock(clock)?.refusal == .logsItself("Sit") && store.runningTimer == nil)
        #expect(store.addListEntry(notes, text: "x").refusal == .logsItself("Notes"))
        #expect(store.addRow(form, fields: [FieldValue(raw: ["key": "a", "value": 1])]).refusal == .logsItself("Form"))
        #expect(world.queued.isEmpty)
    }

    /// Refusing a clock leaves the one that runs alone, and one that ran before
    /// its tracker was linked is logged when it stops.
    @Test func clocks() async {
        await start()
        let sit = w.link("sit", "mindfulSession", here: false, value: ["inputMethod": "clock"], collection: "time")
        store.updateTracker(sit, ["health": .remove])
        let read = world.create(.time, "read", name: "Read")
        store.startClock(sit)
        world.clock.advance(seconds: 300)
        store.updateTracker(sit, ["health": .set(["metric": "mindfulSession", "direction": "read"])])
        #expect(store.startClock(sit)?.refusal == .logsItself("Sit") && store.runningTimer?.trackerUri == sit.uri)
        #expect(store.startClock(read)?.ok == true)
        #expect(store.entries(for: sit.uri).map(\.entry.value) == [300])
    }

    /// A workout tracker takes a run by hand beside what comes in (C-214), and
    /// one that only saves takes everything.
    @Test func notRefused() async {
        await start()
        let run = w.link("run", "workout", value: ["entryMode": "workout", "sport": "run",
                                            "fields": .array([["key": "distance", "label": "Distance", "type": "number", "unit": "m", "scale": 3, "dimension": "distance"]])],
                         collection: "dataset")
        #expect(store.addRow(run, fields: [FieldValue(raw: ["key": "distance", "value": 5_000_000])]).ok)
        let water = w.link("water", "water", .write)
        #expect(store.logNumber(water, value: 2).ok)
    }

    /// What the screens offer is what the store takes: a tracker that fills in
    /// and saves is logged by hand on the device that does both, while Apple
    /// Health takes it, and says why not anywhere else.
    @Test func offeredWhereItIsTaken() async throws {
        await start()
        let water = w.link("water", "water", .both, value: ["inputMethod": "counter"])
        let sit = w.link("sit", "mindfulSession", .both, value: ["inputMethod": "clock"], collection: "time")
        let steps = w.link("steps", "steps")
        func foot(_ t: RepoRecord) -> PageFoot {
            TrackerPage.mainAction(t, store.readEntries(for: t.uri), running: nil, device: w.device.entry(t.uri), now: world.clock.now(),
                                   cal: V.london, locale: world.clock.locale, viewer: store.unitsViewer)
        }
        func tap(_ t: RepoRecord) -> OneTapKind? {
            OneTap.action(for: t, entries: [], running: nil, device: w.device.entry(t.uri), now: world.clock.now(), cal: V.london, locale: Units.enUS)?.kind
        }
        func refusal(_ t: RepoRecord) -> String { TrackerPageLog.refusal(for: t, device: w.device.entry(t.uri)) }
        await store.reconcileRecentDays()
        #expect(foot(water).main?.label == "Log Water" && foot(water).reason.isEmpty && tap(water) == .step && refusal(water).isEmpty)
        #expect(foot(sit).main?.kind == .start && tap(sit) == .start && refusal(sit).isEmpty)
        #expect(foot(steps).main == nil && tap(steps) == nil && refusal(steps) == HealthWords.logsItself("Steps"))
        #expect(store.startClock(sit) == nil && store.runningTimer?.trackerUri == sit.uri)
        #expect(!store.trackerSnapshot(water).isConnected && store.trackerSnapshot(water).fillsIn && store.trackerSnapshot(steps).isConnected)
        // It still fills in, so no check-in asks for it.
        #expect(!CheckinSetup.canAsk(water, device: w.device.entry(water.uri)))
        // Turned off in Settings, and seen the next time the app is in front.
        w.health.setSaveStatus(.denied)
        await store.reconcileRecentDays()
        #expect(foot(water).main == nil && tap(water) == nil && refusal(water) == HealthWords.logsItself("Water"))
        #expect(store.logNumber(water, value: 5).refusal == .logsItself("Water") && store.trackerSnapshot(water).isConnected)
        // On a device that doesn't sync it.
        w.health.setSaveStatus(.allowed)
        let there = w.link("tea", "water", .both, here: false)
        #expect(refusal(there) == HealthWords.logsItself("Tea"))
    }

    /// The sheet that turns it on has just asked.
    @Test func offeredAsSoonAsItIsLinked() async {
        await start()
        let water = world.create(.number, "water", name: "Water")
        store.updateTracker(water, ["dimension": .set("volume"), "unit": .set("ml"), "scale": .set(0)])
        let both = HealthChoice(preset: "water", read: true, save: true, destination: .device, copyPast: false)
        #expect(store.applyHealth(HealthApply(choice: both, linkIn: .record), to: water.uri))
        #expect(w.device.entry(water.uri)?.savesHere == true && HealthDeviceState.decode(w.file.data).trackers[water.uri]?.savesHere == true)
        let read = HealthChoice(preset: "water", read: true, save: false, destination: .device, copyPast: false)
        #expect(store.applyHealth(HealthApply(choice: read, linkIn: .record), to: water.uri))
        #expect(w.device.entry(water.uri)?.savesHere == false)
    }

    /// The log sheet says where such a figure goes, and asks for no note, which
    /// nothing would keep.
    @Test func whatTheSheetSaysOfIt() async {
        await start()
        let water = w.link("water", "water", .both, copiesFrom: nil), tea = w.link("tea", "water", .both, copiesFrom: "2026-10-01")
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        w.entry(water, "2026-10-17", 300)
        func sheet(_ t: RepoRecord, _ date: String) -> LogSheetState {
            LogSheetState(.init(tracker: t.uri, date: date, rkey: nil, edit: false), LogSheetState.Reading(
                context: ProjectContext(trackers: store.trackers, entriesByTracker: store.typedEntriesByTracker, partsState: store.partsState),
                load: store.loadFacts, checkinsKnown: true, online: true, writable: false, health: w.device.state.trackers, word: .iPad,
                now: world.clock.now(), cal: V.london, locale: world.clock.locale, viewer: store.unitsViewer))
        }
        let today = sheet(water, Self.today)
        #expect(today.notePlaceholder == nil && today.privacy == PrivacySentence(kind: "device", text:
            "What you log here goes into Apple Health. The day shows Apple Health’s total, on this iPad only, so none of it goes into your account."))
        #expect(sheet(tea, Self.today).privacy == PrivacySentence(kind: "off-profile", text:
            "What you log here goes into Apple Health. The day shows Apple Health’s total, and that total is copied into the tracker."))
        // A day of theirs from before is an entry like any other.
        let before = sheet(water, "2026-10-17")
        #expect(before.notePlaceholder != nil && before.privacy?.kind == "public")
    }

    // MARK: Only shown here

    /// An edit or a delete of what is only shown never writes it.
    @Test func whatIsOnlyShownIsNeverWritten() async throws {
        await start()
        let sit = w.link("sit", "mindfulSession", value: ["inputMethod": "clock"], collection: "time")
        w.health.setEvents("mindfulSession", [.init(rkey: "3lx", date: Self.today, fields: ["value": 600, "startedAt": "2026-10-18T07:00:00.000Z", "endedAt": "2026-10-18T07:10:00.000Z"])])
        await store.reconcileRecentDays()
        let shown = try #require(store.readEntries(for: sit.uri).first)
        #expect(!store.editTimeEntry(sit, entry: shown, note: .some("Calm")).ok)
        store.deleteTimeEntry(sit, entry: shown)
        #expect(!store.editListEntry(sit, entry: shown, text: .some("Calm")).ok && !store.editRow(sit, entry: shown, note: .some("Calm")).ok)
        store.deleteListEntry(sit, entry: shown)
        store.deleteRow(sit, entry: shown)
        #expect(world.queued.isEmpty && store.entries(for: sit.uri).isEmpty && store.readEntries(for: sit.uri).count == 1)
    }

    /// A day logged by hand before Apple Health filled it in is its owner's to
    /// take out; one copied comes back, so it isn't.
    @Test func aDayOfTheirsIsDeleted() async {
        await start()
        let steps = w.link("steps", "steps")
        w.entry(steps, Self.today, 300)
        w.entry(steps, "2026-10-17", 90, auto: true)
        store.clearDay(steps, date: Self.today)
        store.clearDay(steps, date: "2026-10-17")
        #expect(w.stored(steps) == ["17 = 90 auto"] && w.queued(steps) == ["- 18"])
    }

    // MARK: Saved to Apple Health

    @Test func onlyWhatSomeoneLoggedIsSaved() async {
        await start()
        let water = w.link("water", "water", .write)
        store.logNumber(water, value: 500)
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 500"])
        // An edit replaces it, and a clear takes it out.
        store.editDay(water, date: Self.today, value: 750)
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 750"] && w.shown(water) == ["18 = 750"])
        store.clearDay(water, date: Self.today)
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty)
        // One another app counted is no one's log.
        w.entry(water, "2026-10-17", 90, auto: true)
        store.saveRecentToHealth()
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty)
    }

    /// Refused in Apple Health, or locked: made up for after a load.
    @Test func savedLater() async {
        await world.signIn()
        let water = w.link("water", "water", .write)
        w.health.setLocked(true)
        store.logNumber(water, value: 500)
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty && world.messages.isEmpty)
        w.health.setLocked(false)
        w.health.setSaveStatus(.denied)
        await store.load()
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty)
        w.health.setSaveStatus(.allowed)
        // Logged on another device meanwhile, one of them long ago.
        w.entry(water, "2026-10-16", 300)
        w.entry(water, "2026-10-02", 200)
        await store.load()
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-16 = 300", "2026-10-18 = 500"])
    }

    /// Two quick edits are one save each, the last one standing.
    @Test func aBurst() async {
        await start()
        let water = w.link("water", "water", .write)
        for value in 1 ... 5 { store.logNumber(water, value: value) }
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 5"])
        #expect(w.health.takeAsked().filter { $0.hasPrefix("save ") }.count == 1)
    }

    // MARK: Typed through (invariant 5)

    @Test func aDayThatBothFillsInAndSaves() async {
        await start()
        let water = w.link("water", "water", .both, copiesFrom: "2026-10-01")
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        #expect(w.shown(water) == ["18 = 500 auto"])
        #expect(store.typedEntriesByTracker[water.uri] == store.readEntries(for: water.uri), "what the log sheet starts from")

        // Two glasses more: this app's own sample holds them.
        #expect(store.logNumber(water, value: 200, op: .add).ok)
        #expect(w.shown(water) == ["18 = 700 auto"], "at once")
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 200"] && w.shown(water) == ["18 = 700 auto"])
        // The day's total typed.
        store.editDay(water, date: Self.today, value: 1000)
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 500"] && w.shown(water) == ["18 = 1000 auto"])
        #expect(w.queued(water) == ["18 = 1000 auto"], "never by hand")
        // Less than the others have.
        store.logNumber(water, value: 100)
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 500"] && w.shown(water) == ["18 = 1000 auto"])
        #expect(world.messages.contains(HealthWords.holdsMore("Water")))
        // Cleared: only ours goes.
        world.dismissToasts()
        store.clearDay(water, date: Self.today)
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty && w.shown(water) == ["18 = 500 auto"])
        #expect(world.messages == [HealthWords.holdsMore("Water")])
    }

    /// Steps tapped faster than they are saved all count.
    @Test func aCounterTappedFast() async {
        await start()
        let glasses = w.link("glasses", "water", .both, value: ["inputMethod": "counter"])
        w.health.set("water", ["2026-10-18": 1])
        await store.reconcileRecentDays()
        let gate = w.health.hold()
        #expect(store.stepCounter(glasses, delta: 1) == CounterResult(ok: true, value: 2))
        #expect(store.stepCounter(glasses, delta: 1) == CounterResult(ok: true, value: 3))
        #expect(store.stepCounter(glasses, delta: 1).value == 4)
        w.health.letGo()
        gate.open()
        await world.settle()
        #expect(w.health.saved(for: glasses.uri) == ["2026-10-18 = 3"] && w.shown(glasses) == ["18 = 4 auto"])
        #expect(world.queued.isEmpty && world.haptics.felt == [.light, .light, .light])
    }

    /// A type that is one figure, not a sum: the last one typed is it.
    @Test func aFigureThatDoesNotAddUp() async {
        await start()
        let weight = w.link("weight", "bodyMass", .both, value: ["scale": 1])
        w.health.set("bodyMass", ["2026-10-18": 71.4])
        await store.reconcileRecentDays()
        #expect(w.shown(weight) == ["18 = 714 auto"])
        store.logNumber(weight, value: 702)
        await world.settle()
        #expect(w.health.saved(for: weight.uri) == ["2026-10-18 = 70.2"] && w.shown(weight) == ["18 = 702 auto"])
        // Cleared, the other app's is the day's again: that is no failure.
        store.clearDay(weight, date: Self.today)
        await world.settle()
        #expect(w.shown(weight) == ["18 = 714 auto"] && world.messages.isEmpty)
    }

    @Test func notSaved() async {
        await start()
        let water = w.link("water", "water", .both)
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        w.health.setLocked(true)
        #expect(store.logNumber(water, value: 900).ok)
        #expect(w.shown(water) == ["18 = 900 auto"])
        await world.settle()
        #expect(w.shown(water) == ["18 = 500 auto"] && world.messages == [HealthWords.notSaved])
    }

    /// The tracker's own bounds are kept, on the day's total.
    @Test func outOfBounds() async {
        await start()
        let water = w.link("water", "water", .both, value: ["entry": ["max": 800]])
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        let result = store.logNumber(water, value: 400, op: .add)
        await world.settle()
        #expect(!result.ok && w.shown(water) == ["18 = 500 auto"] && w.health.saved(for: water.uri).isEmpty)
    }

    /// A day logged by hand before it was linked stays an entry of theirs.
    @Test func aDayLoggedByHandBefore() async {
        await start()
        let water = w.link("water", "water", .both)
        w.entry(water, Self.today, 300)
        w.health.set("water", ["2026-10-18": 100])
        await store.reconcileRecentDays()
        #expect(w.shown(water) == ["18 = 300"])
        store.editDay(water, date: Self.today, value: 400)
        await world.settle()
        #expect(w.shown(water) == ["18 = 400"] && w.queued(water) == ["18 = 400 (by hand)"])
        // What it lacks beside the others'.
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 300"])
        // As the entry it is: the same one saved again is known by it.
        let saved = try? await w.health.saved(for: water, link: HealthCase.link("water", .both))
        #expect(saved?.map(\.value["createdAt"]) == ["2026-10-18T12:00:00.000Z"])
        store.clearDay(water, date: Self.today)
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty && w.shown(water) == ["18 = 100 auto"])
    }

    /// Saving isn't allowed: it takes nothing by hand.
    @Test func bothButNotAllowed() async {
        await start()
        let water = w.link("water", "water", .both)
        #expect(store.maySaveToHealth(water.uri))
        w.health.setSaveStatus(.denied)
        #expect(store.logNumber(water, value: 5).refusal == .logsItself("Water"))
        #expect(!store.maySaveToHealth(water.uri) && !store.maySaveToHealth("at://did:plc:x/to.atpota.tracker.number/gone"))
    }

    // MARK: What changes while it is on its way

    /// Stopped, or an account forgotten, before Apple Health answered: the
    /// figure isn't saved, and nothing of it is shown again.
    @Test(arguments: ["saving", "stopped", "forgotten", "another type"])
    func takenBackWhileTyping(_ how: String) async {
        await start()
        let water = w.link("water", "water", .both)
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        let gate = w.health.hold()
        #expect(store.logNumber(water, value: 900).ok)
        await world.settle()
        #expect(w.health.takeAsked().last == "days water 2026-10-18 1")
        switch how {
        case "saving": store.applyHealth(HealthApply(choice: HealthChoice(preset: "water", read: true, save: false, destination: .device,
                                                                          copyPast: false), linkIn: .record), to: water.uri)
        case "stopped": store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: water.uri)
        case "forgotten": store.forgetHealth(did: StoreWorld.me)
        default: store.applyHealth(HealthApply(choice: HealthChoice(preset: "caffeine", read: true, save: true, destination: .device,
                                                                    copyPast: false), linkIn: .record), to: water.uri)
        }
        w.health.letGo()
        gate.open()
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty)
        #expect(!w.health.takeAsked().contains { $0.hasPrefix("save ") })
        #expect(w.shown(water) == (how == "saving" ? ["18 = 500 auto"] : []))
        #expect(how == "saving" || w.overlay.entriesByTracker.isEmpty)
        #expect(world.messages.isEmpty)
    }

    /// The same when Apple Health couldn't be asked: the figure from before
    /// isn't put back under a link that is no more.
    @Test func stoppedAndNotSaved() async {
        await start()
        let water = w.link("water", "water", .both)
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        w.health.setLocked(true)
        let gate = w.health.hold()
        store.logNumber(water, value: 900)
        await world.settle()
        store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: water.uri)
        w.health.letGo()
        gate.open()
        await world.settle()
        #expect(w.overlay.entriesByTracker.isEmpty && world.messages.isEmpty)
    }

    /// Two typed one after the other, neither saved: the day is what it was,
    /// not the first of them.
    @Test func twoTypedAndNeitherSaved() async {
        await start()
        let water = w.link("water", "water", .both)
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        w.health.setLocked(true)
        store.logNumber(water, value: 700)
        store.logNumber(water, value: 900)
        await world.settle()
        #expect(w.shown(water) == ["18 = 500 auto"] && world.messages == [HealthWords.notSaved, HealthWords.notSaved])
    }

    /// A day's own entry on a tracker that both fills in and saves waits for
    /// Apple Health twice before it is saved.
    @Test func takenBackWhileSaving() async {
        await start()
        let water = w.link("water", "water", .both)
        w.entry(water, Self.today, 300)
        w.health.set("water", ["2026-10-18": 100])
        let gate = w.health.hold()
        store.editDay(water, date: Self.today, value: 400)
        await world.settle()
        store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: water.uri)
        w.health.letGo()
        gate.open()
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty && w.stored(water) == ["18 = 400"])
    }

    /// "Also remove what was saved" takes out a figure that was on its way.
    @Test func removedWhileTyping() async {
        await start()
        let water = w.link("water", "water", .both)
        w.health.set("water", ["2026-10-18": 500])
        await store.reconcileRecentDays()
        store.logNumber(water, value: 600)
        await world.settle()
        #expect(w.health.saved(for: water.uri) == ["2026-10-18 = 100"])
        // The save itself has begun by the time it is turned off.
        let gate = w.health.hold("save ")
        store.logNumber(water, value: 900)
        await world.settle()
        store.applyHealth(HealthApply(choice: nil, linkIn: .record, removeSaved: true), to: water.uri)
        await world.settle()
        gate.open()
        await world.settle()
        #expect(w.health.saved(for: water.uri).isEmpty)
        #expect(world.messages == [JSText.trim(HealthWords.removedSamples(1, locale: Units.enUS))])
    }

    /// Entries of a private space that couldn't be read aren't entries deleted:
    /// what was saved of them to Apple Health stays.
    @Test func whatASpaceDidNotGiveIsNotGone() async throws {
        let (uri, rkey) = w.linkInSpace("water", "water", .write, day: Self.today, 100)
        await world.signIn()
        await world.settle()
        #expect(store.entries(for: uri).count == 1 && w.health.saved(for: uri) == ["2026-10-18 = 100"])
        // The host answers for the space, but for its entries, load after load.
        world.services.fail { $0.space != nil && $0.reads(.entry) ? StoreWorld.error(503) : nil }
        for _ in 0 ... StoreLimits.spaceFailLimit {
            await store.load()
            await world.settle()
        }
        #expect(store.entries(for: uri).count == 1, "they stay while their tracker does")
        #expect(w.health.saved(for: uri) == ["2026-10-18 = 100"])
        // Read again, and deleted there: now it is gone.
        world.services.fail { _ in nil }
        world.host.remove(did: V.me, collection: "\(V.ns).entry", rkey: rkey, space: V.personal)
        await store.load()
        await world.settle()
        #expect(w.health.saved(for: uri).isEmpty)
    }
}
