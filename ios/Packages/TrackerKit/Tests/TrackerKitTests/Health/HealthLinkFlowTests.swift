// The link sheet's steps (docs/ios/port/25-health-opt-in.md §4, §9.6's Flow
// table F1 to F18), with `HealthCase`'s bases.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthLinkFlowTests {
    typealias K = HealthCase

    static func choice(_ preset: String, read: Bool = true, save: Bool = false, _ to: HealthWhere = .device,
                       copyPast: Bool = false) -> HealthChoice {
        HealthChoice(preset: preset, read: read, save: save, destination: to, copyPast: copyPast)
    }

    static func flow(_ original: HealthChoice?, _ choice: HealthChoice,
                     _ origin: HealthLinkFlow.Origin = .settings) -> HealthLinkFlow {
        HealthLinkFlow(origin: origin, original: original, choice: choice, device: .iPhone)
    }

    /// Sends the events and returns what the last one did.
    @discardableResult
    static func send(_ flow: inout HealthLinkFlow, _ events: HealthFlowEvent..., tracker: HealthTrackerFacts = K.facts(),
                     flags: HealthFlags = K.flags) -> [HealthFlowEffect] {
        var effects: [HealthFlowEffect] = []
        for event in events { effects = flow.send(event, now: K.now, cal: K.cal, tracker: tracker, flags: flags) }
        return effects
    }

    static func applied(_ effects: [HealthFlowEffect]) -> HealthApply? {
        effects.compactMap { if case .apply(let a) = $0 { a } else { nil } }.first
    }

    static let water = K.facts("Water", uri: "at://did:plc:abc/to.atpota.tracker.number/w")
    static let asked = HealthReceipt(explainedAt: "2026-10-20T09:12:04.000Z", wordsVersion: 1, requestedRead: ["water"],
                                     requestedSave: ["water"], requestedAt: "2026-10-20T09:12:04.000Z")

    @Test func linkingF1toF3() {
        let both = Self.choice("water", save: true)
        var f = Self.flow(nil, both)
        // F1
        #expect(Self.send(&f, .next(request: .shouldRequest), tracker: Self.water).isEmpty)
        #expect(f.step == .explain)
        // F2, and nothing leaves the explainer but its one button.
        #expect(Self.send(&f, .cancel, tracker: Self.water).isEmpty)
        #expect(f.step == .explain)
        #expect(Self.send(&f, .continueToSystem, tracker: Self.water)
            == [.requestAccess(read: ["water"], save: ["water"], workouts: [])])
        #expect(f.step == .waiting)
        // F3
        let effects = Self.send(&f, .systemFinished(.completed(save: .allowed, limitedFrom: nil)), tracker: Self.water)
        #expect(f.step == .outcome)
        #expect(f.outcome == .linked(save: .allowed, limitedFrom: nil))
        #expect(effects == [.apply(HealthApply(choice: both, linkIn: .record, receiptRequest: Self.asked)),
                            .haptic(.success), .announce("Water uses Apple Health")])
        #expect(Self.send(&f, .done, tracker: Self.water) == [.close])
        #expect(f.step == .closed)
    }

    @Test func copyingF4toF6() {
        var f = Self.flow(nil, Self.choice("steps", .tracker))
        // F4
        #expect(Self.send(&f, .next(request: .unnecessary)).isEmpty)
        #expect(f.step == .confirmCopy)
        // F5
        var kept = f
        let onDevice = Self.send(&kept, .keepOnDevice)
        #expect(kept.step == .outcome)
        #expect(kept.choice.destination == .device)
        #expect(onDevice == [.apply(HealthApply(choice: Self.choice("steps"), linkIn: .record)), .haptic(.success),
                             .announce("Steps uses Apple Health")])
        // F6
        let copied = Self.send(&f, .confirmCopy)
        #expect(f.step == .outcome)
        #expect(Self.applied(copied)?.choice == Self.choice("steps", .tracker))
        #expect(Self.applied(copied)?.consent
            == CopyConsent(metric: "steps", confirmedAt: "2026-10-20T09:12:04.000Z", wordsVersion: 1, from: "2026-10-20",
                           copyPast: false, repo: .publicRepo, origin: .settings))
    }

    @Test func pastDaysOnlyFromAFirstDay() {
        func consent(_ first: String?) -> CopyConsent? {
            var f = Self.flow(nil, Self.choice("steps", .tracker))
            f.firstDayHere = first
            return Self.applied(Self.send(&f, .next(request: .unnecessary), .setCopyPast(true), .confirmCopy))?.consent
        }
        #expect(consent("2026-03-12") == HealthCase.consent(copyPast: true, pastFrom: "2026-03-12").confirmed)
        #expect(consent(nil) == HealthCase.consent().confirmed)
        #expect(consent("2026-10-20") == HealthCase.consent().confirmed)
    }

    @Test func stoppingF7toF8() {
        var f = Self.flow(Self.choice("steps", .tracker), Self.choice("steps"))
        // F7
        #expect(Self.send(&f, .next(request: .unnecessary)).isEmpty)
        #expect(f.step == .confirmStop)
        #expect(f.stops == [.copying])
        // F8
        var stopped = f
        #expect(Self.send(&stopped, .confirmStop(keepCopied: true, removeSaved: false))
            == [.apply(HealthApply(choice: Self.choice("steps"), linkIn: .record, stopCopying: true)),
                .toast("Its figures stay on this iPhone from now on."), .close])
        #expect(stopped.step == .closed)
        // Deleting what it copied says how many.
        var tracker = K.facts()
        tracker.copiedCount = 214
        let deleted = Self.send(&f, .confirmStop(keepCopied: false, removeSaved: true), tracker: tracker)
        #expect(Self.applied(deleted)?.deleteCopied == true)
        // Nothing it saved goes, since saving isn't what stops.
        #expect(Self.applied(deleted)?.removeSaved == false)
        #expect(deleted.contains(.toast("Its figures stay on this iPhone from now on. Deleted 214 entries.")))
    }

    @Test func sensitiveTypesF9() {
        var f = Self.flow(nil, Self.choice("stateOfMind"))
        Self.send(&f, .setDestination(.tracker), .setSave(true))
        #expect(f.choice == Self.choice("stateOfMind"))
        // Its link never goes in the record.
        let effects = Self.send(&f, .next(request: .unnecessary))
        #expect(Self.applied(effects)?.linkIn == .device)
        // Picking one takes back what the last could do.
        var g = Self.flow(nil, Self.choice("water", save: true, .tracker))
        Self.send(&g, .setPreset("alcoholicDrinks"))
        #expect(g.choice == Self.choice("alcoholicDrinks"))
        // Copying off in this build, or a type that is only read.
        var h = Self.flow(nil, Self.choice("steps"))
        Self.send(&h, .setDestination(.tracker), .setSave(true), flags: HealthFlags(copying: false, minimumWordsVersion: 1))
        #expect(h.choice == Self.choice("steps"))
    }

    @Test func restrictedF10() {
        var f = Self.flow(nil, Self.choice("water", save: true))
        Self.send(&f, .next(request: .shouldRequest), .continueToSystem, tracker: Self.water)
        let effects = Self.send(&f, .systemFinished(.restricted), tracker: Self.water)
        #expect(f.step == .outcome)
        #expect(f.outcome == .restricted)
        #expect(effects == [.announce("Apple Health isn’t available")])
        // Only a failure tries again, without the explainer.
        #expect(Self.send(&f, .retry, tracker: Self.water).isEmpty)
        var g = Self.flow(nil, Self.choice("water", save: true))
        Self.send(&g, .next(request: .unknown), .continueToSystem, .systemFinished(.failed), tracker: Self.water)
        #expect(g.outcome == .failed)
        #expect(Self.send(&g, .retry, tracker: Self.water)
            == [.requestAccess(read: ["water"], save: ["water"], workouts: [])])
        #expect(g.step == .waiting)
        let linked = Self.send(&g, .systemFinished(.completed(save: .denied, limitedFrom: "2026-09-21")), tracker: Self.water)
        #expect(g.outcome == .linked(save: .denied, limitedFrom: "2026-09-21"))
        #expect(Self.applied(linked)?.limitedFrom == "2026-09-21")
    }

    @Test func nothingChosenF11() {
        var f = Self.flow(nil, Self.choice("water", read: false))
        #expect(Self.send(&f, .next(request: .unknown)) == [.announce("Choose at least one to continue")])
        #expect(f.step == .choose)
        #expect(f.blocker == "Choose at least one to continue")
        Self.send(&f, .setRead(true))
        #expect(f.blocker == nil)
        // The same choice again, whatever a setting without effect says.
        let steps = Self.choice("steps")
        var g = Self.flow(steps, steps)
        #expect(Self.send(&g, .setCopyPast(true), .next(request: .unnecessary)) == [.announce("Nothing has changed")])
        #expect(Self.send(&g, .cancel) == [.close])
    }

    @Test func firstRunF12() throws {
        var f = try #require(HealthLinkFlow.firstRun([K.preset("steps"), K.preset("sleep")], device: .iPhone))
        Self.send(&f, .next(request: .shouldRequest))
        #expect(f.step == .explain)
        #expect(Self.send(&f, .continueToSystem) == [.requestAccess(read: ["steps", "sleep"], save: [], workouts: [])])
        let effects = Self.send(&f, .systemFinished(.completed(save: .notApplicable, limitedFrom: nil)))
        #expect(f.step == .closed)
        #expect(effects == [.recordRequest(HealthReceipt(
            explainedAt: "2026-10-20T09:12:04.000Z", wordsVersion: 1, requestedRead: ["steps", "sleep"],
            requestedAt: "2026-10-20T09:12:04.000Z")), .close])
        // Nothing to ask: on at once, with nothing to keep. Restricted: the same, and first run goes on.
        var g = try #require(HealthLinkFlow.firstRun([K.preset("steps")], device: .iPhone))
        #expect(Self.send(&g, .next(request: .unnecessary)) == [.close])
        var h = try #require(HealthLinkFlow.firstRun([K.preset("steps")], device: .iPhone))
        #expect(Self.send(&h, .next(request: .unknown), .continueToSystem, .systemFinished(.restricted)) == [.close])
        #expect(h.outcome == .restricted)
        #expect(HealthLinkFlow.firstRun([], device: .iPhone) == nil)
    }

    @Test func agreeingToMoreF13toF15() throws {
        let wider = K.workout.with { $0.tracker.scope = K.b }
        // F13
        let f = try #require(wider.scopeStart(.unnecessary))
        #expect(f.origin == .scope && f.step == .confirmCopy)
        // F14
        var agreed = f
        let effects = Self.send(&agreed, .confirmCopy, tracker: wider.tracker)
        #expect(agreed.step == .closed)
        #expect(effects.dropFirst() == [.toast("Saved."), .close])
        #expect(Self.applied(effects)?.consent
            == CopyConsent(metric: "workout", sport: "run", confirmedAt: "2026-10-20T09:12:04.000Z", wordsVersion: 1, from: "2026-10-20",
                           copyPast: false, repo: .publicRepo, origin: .scope, scope: K.b))
        #expect(Self.applied(effects)?.keepsRecord == true)
        // F15
        var later = f
        #expect(Self.send(&later, .keepOnDevice, tracker: wider.tracker).isEmpty)
        #expect(Self.send(&later, .notNow, tracker: wider.tracker) == [.close])
        #expect(later.step == .closed)
        // The days agreed to before stay.
        let past = wider.with {
            $0.copy = K.consent(from: "2026-10-02", copyPast: true, pastFrom: "2026-09-01", scope: K.a)
            $0.link?.publishFrom = "2026-10-02"
        }
        var g = try #require(past.scopeStart(.unnecessary))
        let again = Self.applied(Self.send(&g, .confirmCopy, tracker: wider.tracker))?.consent
        #expect(again?.from == "2026-10-02" && again?.copyPast == true && again?.pastFrom == "2026-09-01")
    }

    @Test func askingForMoreF16toF18() throws {
        let covered = K.workout.with {
            $0.copy?.scope = K.b
            $0.tracker.scope = K.b
            $0.tracker.reads = HealthWorkoutReads(sport: "run", columns: ["distance", "moving", "elevation", "hr", "calories"],
                                                  route: true)
        }
        // F16
        var f = try #require(covered.scopeStart(.shouldRequest))
        #expect(f.origin == .scope && f.step == .explain)
        // F17
        #expect(Self.send(&f, .continueToSystem, tracker: covered.tracker) == [.requestAccess(
            read: ["workout"], save: [],
            workouts: [HealthWorkoutReads(sport: "run", columns: ["distance", "moving", "elevation", "hr", "calories"],
                                          route: true)])])
        let effects = Self.send(&f, .systemFinished(.completed(save: .notApplicable, limitedFrom: nil)),
                                tracker: covered.tracker)
        #expect(f.step == .outcome)
        #expect(Self.applied(effects)?.consent == nil)
        // F18
        #expect(K.workout.with { $0.copy?.scope = K.b }.scopeStart(.unnecessary) == nil)
        let deviceOnly = K.workout.with { $0.link?.publish = false; $0.tracker.scope = K.b }
        #expect(deviceOnly.scopeStart(.unnecessary) == nil)
        // Kept on this device it still asks for a new type; read by another, or not here, it doesn't.
        #expect(deviceOnly.scopeStart(.shouldRequest)?.step == .explain)
        #expect(covered.with { $0.tracker.reader = K.otherReader }.scopeStart(.shouldRequest) == nil)
        #expect(covered.with { $0.entry?.syncHere = false }.scopeStart(.shouldRequest) == nil)
        #expect(K.base.scopeStart(.shouldRequest) == nil)
        // Both: agreed first, then asked.
        let both = covered.with { $0.copy?.scope = K.a }
        var g = try #require(both.scopeStart(.shouldRequest))
        #expect(g.step == .confirmCopy)
        #expect(Self.send(&g, .confirmCopy, tracker: covered.tracker).isEmpty)
        #expect(g.step == .explain)
    }

    // MARK: Beyond the table

    @Test func stoppingEverything() {
        var f = HealthLinkFlow.stopping(Self.choice("water", save: true), device: .iPhone)
        #expect(f.step == .confirmStop && f.stops == [.all])
        var kept = f
        #expect(Self.send(&kept, .cancelStop, tracker: Self.water) == [.close])
        let effects = Self.send(&f, .confirmStop(keepCopied: true, removeSaved: true), tracker: Self.water)
        #expect(effects == [.apply(HealthApply(choice: nil, linkIn: .record, removeSaved: true)),
                            .toast("Water no longer uses Apple Health."), .close])
        // One that only filled in stops only that, and says its figures go.
        var only = HealthLinkFlow.stopping(Self.choice("water"), device: .iPhone)
        #expect(only.stops == [.reading] && only.losesFigures && !kept.choice.read && kept.losesFigures)
        #expect(Self.send(&only, .confirmStop(keepCopied: true, removeSaved: true), tracker: Self.water)
            == [.apply(HealthApply(choice: nil, linkIn: .record)),
                .toast("Water no longer fills in from Apple Health."), .close])
        // Nothing left in Choose isn't a stop: that is its own button.
        var g = Self.flow(Self.choice("water"), Self.choice("water", read: false))
        #expect(Self.send(&g, .next(request: .unnecessary)) == [.announce("Choose at least one to continue")])
        // "Keep using it" goes back to Choose when that is where it came from.
        var h = Self.flow(Self.choice("water", save: true), Self.choice("water"))
        Self.send(&h, .next(request: .unnecessary))
        #expect(h.stops == [.saving])
        Self.send(&h, .cancelStop)
        #expect(h.step == .choose)
    }

    @Test func stopThenCopyThenAsk() {
        // Saving off, copying on, and one type more to read: each step in turn, one write at the end.
        var f = Self.flow(Self.choice("water", read: false, save: true), Self.choice("water", .tracker))
        Self.send(&f, .next(request: .shouldRequest), tracker: Self.water)
        #expect(f.step == .confirmStop)
        #expect(Self.send(&f, .confirmStop(keepCopied: true, removeSaved: true), tracker: Self.water).isEmpty)
        #expect(f.step == .confirmCopy)
        #expect(Self.send(&f, .confirmCopy, tracker: Self.water).isEmpty)
        #expect(f.step == .explain)
        #expect(Self.send(&f, .continueToSystem, tracker: Self.water)
            == [.requestAccess(read: ["water"], save: [], workouts: [])])
        let apply = Self.applied(Self.send(&f, .systemFinished(.completed(save: .notApplicable, limitedFrom: nil)),
                                           tracker: Self.water))
        #expect(apply?.removeSaved == true && apply?.stopCopying == false && apply?.consent?.from == "2026-10-20")
    }

    @Test func newTracker() {
        let copying = Self.choice("steps", .tracker)
        var f = Self.flow(nil, copying, .newTracker)
        #expect(Self.send(&f, .next(request: .unnecessary), .confirmCopy).last == .close)
        // A device that can't: the tracker is made without a link.
        var g = Self.flow(nil, Self.choice("steps"), .newTracker)
        #expect(Self.send(&g, .next(request: .shouldRequest), .continueToSystem, .systemFinished(.restricted)) == [.close])
        #expect(g.step == .closed && g.outcome == .restricted)
        var h = Self.flow(nil, Self.choice("steps"), .newTracker)
        Self.send(&h, .next(request: .shouldRequest), .continueToSystem, .systemFinished(.failed))
        #expect(h.step == .outcome)
    }

    @Test func thisDeviceToo() {
        // "Copy from this iPhone too", and keeping it as it is.
        var f = HealthLinkFlow.copyingHere(Self.choice("steps", .tracker), device: .iPhone)
        #expect(f.step == .confirmCopy && f.origin == .takeOver)
        var kept = f
        #expect(Self.send(&kept, .keepOnDevice) == [.close])
        let effects = Self.send(&f, .confirmCopy)
        #expect(effects.dropFirst() == [.toast("Saved."), .close])
        #expect(Self.applied(effects)?.consent?.origin == .takeOver)
        #expect(Self.applied(effects)?.keepsRecord == true)
        // Taking over a tracker another device links, copying and all.
        var g = Self.flow(nil, Self.choice("steps", .tracker), .takeOver)
        Self.send(&g, .next(request: .shouldRequest))
        #expect(g.step == .confirmCopy)
        Self.send(&g, .keepOnDevice)
        #expect(g.step == .explain)
        Self.send(&g, .continueToSystem)
        let taken = Self.send(&g, .systemFinished(.completed(save: .notApplicable, limitedFrom: nil)))
        #expect(Self.applied(taken)?.keepsRecord == true && Self.applied(taken)?.stopCopying == false)
        #expect(taken.last == .announce("Steps uses Apple Health on this iPhone"))
    }

    /// One tracker reads a sport here. Taking over another device's tracker of
    /// that sport, whose record may even be linked first, would turn the
    /// reader off, so Next says whose it is.
    @Test func aSportAlreadyRead() {
        let taken = K.workout.with { $0.tracker.reader = K.otherReader; $0.tracker.readerName = "Long runs" }.tracker
        let words = "Long runs already fills in from your runs in Apple Health on this iPhone."
        for origin in [HealthLinkFlow.Origin.takeOver, .newTracker, .settings] {
            var f = Self.flow(nil, Self.choice("workout-run", .tracker), origin)
            #expect(Self.send(&f, .next(request: .shouldRequest), tracker: taken) == [.announce(words)], "\(origin)")
            #expect(f.step == .choose && f.blocker == words, "\(origin)")
        }
        // Taken while the copy step was up: nothing is written, and it goes on once it is free.
        var f = Self.flow(nil, Self.choice("workout-run", .tracker), .takeOver)
        Self.send(&f, .next(request: .unnecessary), tracker: K.workout.tracker)
        #expect(f.step == .confirmCopy && f.blocker == nil)
        #expect(Self.send(&f, .confirmCopy, tracker: taken) == [.announce(words)])
        #expect(f.step == .confirmCopy && f.blocker == words)
        #expect(Self.applied(Self.send(&f, .confirmCopy, tracker: K.workout.tracker))?.consent?.metric == "workout")
        #expect(f.blocker == nil)
        var g = HealthLinkFlow.copyingHere(Self.choice("workout-run", .tracker), device: .iPhone)
        #expect(Self.send(&g, .confirmCopy, tracker: taken) == [.announce(words)])
        // Stopping is still open to it.
        var h = HealthLinkFlow.stopping(Self.choice("workout-run", .tracker), device: .iPhone)
        #expect(Self.applied(Self.send(&h, .confirmStop(keepCopied: true, removeSaved: false), tracker: taken))
            == HealthApply(choice: nil, linkIn: .record, stopCopying: true))
    }

    /// A sport or a type this build doesn't know can be stopped, never taken over.
    @Test func whatThisBuildCannotRead() {
        let kayak = K.workout.with { $0.tracker.sport = "kayak"; $0.tracker.reader = nil }.tracker
        for (preset, metric, tracker) in [("workout-kayak", "workout", kayak), ("someday", "someday", K.facts())] {
            let stored = HealthChoice(link: K.link(metric, .read, publish: true), preset: preset)
            var f = Self.flow(nil, stored, .takeOver)
            let words = "This version of the app can’t fill it in from Apple Health."
            #expect(Self.send(&f, .next(request: .unnecessary), tracker: tracker) == [.announce(words)], "\(preset)")
            #expect(f.step == .choose, "\(preset)")
            var g = HealthLinkFlow.stopping(stored, device: .iPhone)
            let stopped = Self.applied(Self.send(&g, .confirmStop(keepCopied: true, removeSaved: false), tracker: tracker))
            #expect(stopped == HealthApply(choice: nil, linkIn: metric == "workout" ? .record : .device), "\(preset)")
        }
    }

    /// A record may ask for more than this build does: one an older build
    /// wrote, or copying since turned off (§10.2).
    @Test func aRecordThatAsksForTooMuch() {
        let mood = HealthChoice(link: K.link("stateOfMind", .both, publish: true), preset: "stateOfMind")
        #expect(mood == Self.choice("stateOfMind"))
        #expect(HealthChoice(link: K.link("workout", .both, publish: true), preset: "workout-run")
            == Self.choice("workout-run", .tracker))
        #expect(HealthChoice(link: K.link("someday", .both, publish: true), preset: "someday") == Self.choice("someday"))

        // Taking over a tracker that copies, in a build that doesn't: it fills in here, and nothing is agreed.
        let off = HealthFlags(copying: false, minimumWordsVersion: 1)
        var f = Self.flow(nil, Self.choice("steps", .tracker), .takeOver)
        let effects = Self.send(&f, .next(request: .unnecessary), flags: off)
        #expect(f.step == .outcome)
        #expect(Self.applied(effects) == HealthApply(choice: Self.choice("steps"), linkIn: .record, keepsRecord: true))
        var g = HealthLinkFlow.copyingHere(Self.choice("steps", .tracker), device: .iPhone)
        #expect(Self.send(&g, .confirmCopy, flags: off).isEmpty)
        #expect(Self.send(&g, .keepOnDevice, flags: off) == [.close])
        // Asking again about a link that does nothing here asks for nothing.
        let none = HealthChoice(link: K.link("steps", .write), preset: "steps")
        #expect(HealthLinkFlow.askingAgain(none, device: .iPhone).step == .choose)
    }

    @Test func askingAgain() {
        var f = HealthLinkFlow.askingAgain(Self.choice("water", save: true), device: .iPhone)
        #expect(f.step == .explain)
        #expect(Self.send(&f, .continueToSystem, tracker: Self.water)
            == [.requestAccess(read: ["water"], save: ["water"], workouts: [])])
        let effects = Self.send(&f, .systemFinished(.completed(save: .allowed, limitedFrom: nil)), tracker: Self.water)
        #expect(f.step == .outcome)
        #expect(Self.applied(effects)?.receiptRequest == Self.asked)
    }

    @Test func whatIsAskedIsOnlyWhatIsNew() {
        var f = Self.flow(Self.choice("water"), Self.choice("water", save: true))
        #expect(f.asks.read == [] && f.asks.save == ["water"])
        f.choice.preset = "caffeine"
        #expect(f.asks.read == ["caffeine"] && f.asks.save == ["caffeine"])
        // One already allowed skips the explainer, and still ends on an outcome.
        var g = Self.flow(Self.choice("water"), Self.choice("water", save: true))
        let effects = Self.send(&g, .next(request: .unnecessary, save: .allowed), tracker: Self.water)
        #expect(g.outcome == .linked(save: .allowed, limitedFrom: nil))
        #expect(Self.applied(effects)?.receiptRequest == nil)
    }

    @Test func fixedOnceCopied() {
        var tracker = K.facts()
        tracker.copiedCount = 3
        var f = Self.flow(Self.choice("mindfulMinutes"), Self.choice("mindfulMinutes"))
        Self.send(&f, .setPreset("exerciseMinutes"), tracker: tracker)
        #expect(f.choice.preset == "mindfulMinutes")
        Self.send(&f, .setPreset("exerciseMinutes"))
        #expect(f.choice.preset == "exerciseMinutes")
        // Another tracker reads the sport: it can't be ticked here.
        let taken = K.workout.with { $0.tracker.reader = K.otherReader }.tracker
        var g = Self.flow(nil, Self.choice("workout-run", read: false))
        Self.send(&g, .setRead(true), tracker: taken)
        #expect(!g.choice.read)
    }
}

private extension CopyConsent {
    /// The same, agreed at the flow tests' moment.
    var confirmed: CopyConsent {
        var c = self
        c.confirmedAt = "2026-10-20T09:12:04.000Z"
        return c
    }
}
