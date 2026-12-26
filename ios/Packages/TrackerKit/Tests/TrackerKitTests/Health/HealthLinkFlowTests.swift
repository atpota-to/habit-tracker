// The link sheet's steps (docs/ios/port/25-health-opt-in.md §4, §9.6's Flow
// table F1 to F18), with `HealthCase`'s bases; then How far back
// (26-health-history.md §6.1's table, F1 to F17), with `HealthPastCase`'s.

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
        for event in events { effects = flow.send(event, now: K.now, cal: K.cal, locale: Units.enUS, tracker: tracker, flags: flags) }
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

// MARK: - How far back

@Suite struct HealthPastFlowTests {
    typealias K = HealthPastCase
    typealias Flow = HealthLinkFlowTests

    static let now = JSDate.parse("2026-12-26T09:12:04.000Z", cal: K.cal)!
    static let stamp = "2026-12-26T09:12:04.000Z"
    static let run = HealthCase.workout.tracker
    static let three = [K.workout("c", "2026-11-20"), K.workout("b", "2024-05-01"), K.workout("a", "2019-02-03")]

    @discardableResult
    static func send(_ flow: inout HealthLinkFlow, _ events: HealthFlowEvent..., tracker: HealthTrackerFacts = HealthCase.facts(),
                     flags: HealthFlags = HealthCase.flags) -> [HealthFlowEffect] {
        var effects: [HealthFlowEffect] = []
        for event in events { effects = flow.send(event, now: now, cal: K.cal, locale: Units.enUS, tracker: tracker, flags: flags) }
        return effects
    }

    static func answer(_ past: HealthPastStep?) -> HealthFlowEvent {
        .systemFinished(.completed(save: .notApplicable, limitedFrom: nil, past: past))
    }

    /// A new link, asked through Apple's sheet; `copies`: agreed to first.
    static func linked(_ preset: String = "steps", copies: Bool = false, origin: HealthLinkFlow.Origin = .settings, past: HealthPastStep?,
                       tracker: HealthTrackerFacts = HealthCase.facts()) -> (flow: HealthLinkFlow, effects: [HealthFlowEffect]) {
        var f = Flow.flow(nil, Flow.choice(preset, copies ? .tracker : .device), origin)
        send(&f, .next(request: .shouldRequest), tracker: tracker)
        if copies { send(&f, .confirmCopy, tracker: tracker) }
        send(&f, .continueToSystem, tracker: tracker)
        let effects = send(&f, answer(past), tracker: tracker)
        return (f, effects)
    }

    /// The same for runs, on `all` with the three found.
    static func runs(copies: Bool = false) -> HealthLinkFlow {
        var f = linked("workout-run", copies: copies, past: K.step(start: "2026-12-05", sport: "run"), tracker: run).flow
        send(&f, .setRange(.all), .pastRead(three), tracker: run)
        return f
    }

    /// Opened from the section, on a tracker that copies when it holds a consent.
    static func later(_ past: HealthPastStep, preset: String = "steps", held: CopyConsent? = nil) -> HealthLinkFlow {
        .history(Flow.choice(preset, held == nil ? .device : .tracker), past: past, held: held, device: .iPhone)
    }

    @Test func aFirstLinkF1toF4() {
        // F1
        let (f1, effects) = Self.linked(past: K.step())
        #expect(f1.step == .history && effects.isEmpty)
        #expect(f1.past?.range == .year && f1.pastBox == nil)
        // F2
        var f = f1
        let settled = Self.send(&f, .choosePast)
        #expect(f.step == .outcome && f.past != nil)
        #expect(settled == [
            .apply(HealthApply(choice: Flow.choice("steps"), linkIn: .record, receiptRequest: HealthReceipt(
                explainedAt: Self.stamp, wordsVersion: 1, requestedRead: ["steps"], requestedAt: Self.stamp),
                past: .days(.from("2025-12-27")))),
            .haptic(.success), .announce("Steps uses Apple Health")])
        #expect(Self.send(&f, .done) == [.close])
        #expect(f.past == nil)
        // F3: nothing to choose from, so the defaults, which aren't said.
        for none in [nil, K.step(first: nil)] {
            let (g, effects) = Self.linked(past: none)
            #expect(g.step == .outcome && g.past == nil)
            #expect(Flow.applied(effects) != nil && Flow.applied(effects)?.past == nil)
        }
        // F4
        var h = f1
        let all = Flow.applied(Self.send(&h, .setRange(.all), .choosePast))
        #expect(all?.past == .days(.all) && all?.consent == nil)
        // From today, and a day.
        var today = f1, day = f1
        #expect(Flow.applied(Self.send(&today, .setRange(.start), .choosePast))?.past == .days(.from(K.today)))
        #expect(Flow.applied(Self.send(&day, .setRange(.day), .setDay("2024-05-01"), .choosePast))?.past == .days(.from("2024-05-01")))
    }

    @Test func theBoxF5F6() {
        let agreed = Self.linked(copies: true, past: K.step()).flow
        #expect(agreed.pastBox?.from == "2025-12-27" && agreed.pastBox?.count == 0)
        // F5
        var f = agreed
        let copied = Flow.applied(Self.send(&f, .setRange(.all), .setCopyPast(true), .choosePast))
        #expect(copied?.past == .days(.all))
        #expect(copied?.consent == CopyConsent(metric: "steps", confirmedAt: Self.stamp, wordsVersion: 1, from: K.today, copyPast: true,
                                               pastFrom: "2019-02-03", repo: .publicRepo, origin: .settings))
        // F6: it was ticked for less.
        var g = agreed
        let less = Flow.applied(Self.send(&g, .setCopyPast(true), .setRange(.all), .choosePast))
        #expect(less?.past == .days(.all) && less?.consent?.copyPast == false && less?.consent?.pastFrom == nil)
        // An earlier day the same; a later one keeps it.
        var h = agreed
        Self.send(&h, .setRange(.all), .setCopyPast(true), .setDay("2024-05-01"), .setRange(.day))
        #expect(h.past?.copyPast == true && h.pastBox?.from == "2024-05-01")
        Self.send(&h, .setDay("2024-04-30"))
        #expect(h.past?.copyPast == false)
        // From today there is no box, and it doesn't come back ticked.
        Self.send(&h, .setCopyPast(true), .setRange(.start))
        #expect(h.pastBox == nil && h.past?.copyPast == false)
        Self.send(&h, .setCopyPast(true))
        #expect(h.past?.copyPast == false)
    }

    @Test func puttingItAwayF7() {
        var f = Self.linked(copies: true, past: K.step()).flow
        #expect(Self.send(&f, .setRange(.all), .cancel) == [.close])
        #expect(f.step == .closed && f.past == nil)
    }

    @Test func theListF8toF10() {
        // F8: nothing goes on until it is in.
        var f = Self.linked("workout-run", past: K.step(start: "2026-12-05", sport: "run"), tracker: Self.run).flow
        #expect(f.past?.range == .start && f.past?.isReading == false)
        #expect(Self.send(&f, .setRange(.all), tracker: Self.run).isEmpty)
        #expect(f.past?.isReading == true)
        #expect(Self.send(&f, .choosePast, tracker: Self.run).isEmpty)
        #expect(f.step == .history)
        // Failed, and read again.
        #expect(Self.send(&f, .pastRead(nil), tracker: Self.run).isEmpty)
        #expect(f.past?.hasFailed == true && f.past?.isReading == false)
        #expect(Self.send(&f, .choosePast, tracker: Self.run).isEmpty)
        #expect(Self.send(&f, .retry, tracker: Self.run).isEmpty)
        #expect(f.past?.hasFailed == false && f.past?.isReading == true)
        // The first card needs none, and an answer that comes then is kept.
        var early = f
        Self.send(&early, .setRange(.start), tracker: Self.run)
        #expect(early.past?.isReading == false)
        #expect(Self.send(&early, .pastRead(nil), tracker: Self.run).isEmpty)
        #expect(early.past?.hasFailed == false)
        #expect(Self.send(&early, .pastRead(Self.three), tracker: Self.run).isEmpty)
        #expect(Self.send(&early, .setRange(.year), tracker: Self.run) == [.announce("1 run found")])
        #expect(early.past?.isReading == false)
        #expect(Self.send(&f, .pastRead(Self.three), tracker: Self.run) == [.announce("3 runs found")])
        #expect(f.past?.isReading == false)
        // F9
        #expect(Self.send(&f, .tick("b", false), tracker: Self.run).isEmpty)
        #expect(Flow.applied(Self.send(&f, .choosePast, tracker: Self.run))?.past == .workouts(["a", "c"]))
        // F10
        var g = Self.runs(copies: true)
        Self.send(&g, .tick("b", false), .setCopyPast(true), tracker: Self.run)
        #expect(g.pastBox?.from == "2019-02-03" && g.pastBox?.count == 2)
        let copied = Flow.applied(Self.send(&g, .choosePast, tracker: Self.run))
        #expect(copied?.past == .workouts(["a", "c"]))
        #expect(copied?.consent?.picked == ["a", "c"] && copied?.consent?.copyPast == false && copied?.consent?.from == K.today)
        // The box left off agrees to none of them.
        var h = Self.runs(copies: true)
        let shown = Flow.applied(Self.send(&h, .choosePast, tracker: Self.run))
        #expect(shown?.past == .workouts(["a", "b", "c"]) && shown?.consent?.picked == nil)
        // From the start: none come in.
        var none = Self.runs()
        #expect(Flow.applied(Self.send(&none, .setRange(.start), .choosePast, tracker: Self.run))?.past == .workouts([]))
    }

    @Test func tickingAll() {
        var f = Self.runs()
        let listed = Self.three + [K.workout("d", "2020-01-01", .here)]
        Self.send(&f, .pastRead(listed), tracker: Self.run)
        #expect(Self.send(&f, .tickAll(false), tracker: Self.run) == [.announce("None ticked")])
        #expect(Self.send(&f, .setRange(.year), tracker: Self.run) == [.announce("1 run found")])
        #expect(Self.send(&f, .tickAll(true), tracker: Self.run) == [.announce("1 run ticked")])
        Self.send(&f, .setRange(.all), tracker: Self.run)
        // Only those listed, and never one that can't be.
        #expect(f.past?.ticks == ["a": false, "b": false, "c": true])
        Self.send(&f, .tick("d", true), .tick("nobody", true), tracker: Self.run)
        #expect(f.past?.ticks == ["a": false, "b": false, "c": true])
        #expect(Self.send(&f, .tickAll(true), tracker: Self.run) == [.announce("3 runs ticked")])
        // No box without a consent, whatever is ticked.
        #expect(f.pastBox == nil)
    }

    @Test func aLaterChangeF11toF13() {
        // F11
        var f = Self.later(K.step(was: K.days("2025-12-27")))
        #expect(f.step == .history && !f.wantsPast)
        #expect(Self.send(&f, .choosePast) == [.announce("Nothing has changed")])
        #expect(f.blocker == "Nothing has changed" && f.step == .history)
        // Any answer clears it, and only a change is saved.
        Self.send(&f, .setRange(.all))
        #expect(f.blocker == nil)
        let wider = Self.send(&f, .choosePast)
        #expect(wider == [.apply(HealthApply(choice: Flow.choice("steps"), linkIn: .record, keepsRecord: true, past: .days(.all))),
                          .toast("Saved."), .close])
        #expect(f.step == .closed)
        // F12: the same days, copied now. What is copied from today on stays as it was agreed.
        let held = K.consent(from: "2026-10-02")
        var g = Self.later(K.step(was: K.days("2025-12-27")), held: held)
        let copied = Self.send(&g, .setCopyPast(true), .choosePast)
        var want = held
        want.confirmedAt = Self.stamp
        want.copyPast = true
        want.pastFrom = "2025-12-27"
        #expect(Flow.applied(copied) == HealthApply(choice: Flow.choice("steps", .tracker), linkIn: .record, keepsRecord: true, consent: want))
        #expect(copied.dropFirst() == [.toast("Saved."), .close])
        // F13: the store cuts the one held.
        var h = Self.later(K.step(was: K.days("1970-01-01")), held: K.consent(past: "2019-02-03"))
        #expect(h.pastBox == nil)
        let less = Flow.applied(Self.send(&h, .setRange(.year), .choosePast))
        #expect(less?.past == .days(.from("2025-12-27")) && less?.consent == nil)
        // Nothing earlier is shared: Done alone.
        var none = Self.later(K.step(first: nil, was: K.days(K.today)))
        #expect(Self.send(&none, .choosePast).isEmpty && Self.send(&none, .setRange(.all)).isEmpty)
        #expect(Self.send(&none, .done) == [.close])
        var some = Self.later(K.step(was: K.days(K.today)))
        #expect(Self.send(&some, .done).isEmpty && some.step == .history)
    }

    /// F14: the ways in that never ask, whatever Apple Health gives.
    @Test func whoIsNotAskedF14() throws {
        let past = K.step(), choice = Flow.choice("steps", .tracker)
        func settle(_ start: HealthLinkFlow, _ tracker: HealthTrackerFacts = HealthCase.facts()) -> [HealthLinkFlow.Step] {
            var f = start, steps = [f.step]
            for event in [HealthFlowEvent.next(request: .shouldRequest, past: past), .confirmCopy, .continueToSystem, Self.answer(past)] {
                Self.send(&f, event, tracker: tracker)
                steps.append(f.step)
            }
            #expect(!start.wantsPast && !f.wantsPast && f.past == nil)
            return steps
        }
        let first = try #require(HealthLinkFlow.firstRun([HealthCase.preset("steps")], device: .iPhone))
        #expect(settle(first).last == .closed)
        #expect(settle(.askingAgain(choice, device: .iPhone)).last == .outcome)
        #expect(settle(.copyingHere(choice, device: .iPhone)).last == .closed)
        let wider = HealthCase.workout.with { $0.tracker.scope = HealthCase.b }
        #expect(try !settle(#require(wider.scopeStart(.shouldRequest)), wider.tracker).contains(.history))
        // Nor a change that reads what it read before, or only saves.
        let water = HealthLinkFlowTests.choice("water")
        #expect(!Flow.flow(water, Flow.choice("water", save: true, .tracker)).wantsPast)
        #expect(!Flow.flow(water, Flow.choice("water", read: false, save: true)).wantsPast)
        // One that reads again, or another type, is.
        #expect(Flow.flow(Flow.choice("water", read: false, save: true), water).wantsPast)
        #expect(Flow.flow(water, Flow.choice("steps")).wantsPast)
        for origin in [HealthLinkFlow.Origin.newTracker, .settings, .takeOver] { #expect(Flow.flow(nil, choice, origin).wantsPast) }
    }

    @Test func aNewTrackerF15() {
        var f = Self.linked(origin: .newTracker, past: K.step()).flow
        #expect(f.step == .history)
        let made = Self.send(&f, .choosePast)
        #expect(made.count == 2 && made.last == .close)
        #expect(Flow.applied(made)?.past == .days(.from("2025-12-27")))
        // With nothing to ask, the answer comes with Next.
        var g = Flow.flow(nil, Flow.choice("steps"), .newTracker)
        #expect(Self.send(&g, .next(request: .unnecessary, past: K.step())).isEmpty)
        #expect(g.step == .history)
    }

    @Test func runsAlreadyHereF16() {
        let was = HealthPastStep.Was(firstDay: "2019-02-03", picked: ["a", "b", "c"], stored: ["c"])
        var f = Self.later(K.step(start: "2026-12-05", sport: "run", was: was), preset: "workout-run", held: K.consent(picked: ["c"], sport: "run"))
        #expect(f.past?.range == .all && f.past?.isReading == true)
        #expect(f.pastBox == nil)
        var found = Self.three
        found[0].standing = .here
        #expect(Self.send(&f, .pastRead(found), tracker: Self.run) == [.announce("3 runs found")])
        // The two that show only here could be copied.
        #expect(f.pastBox?.count == 2 && f.pastBox?.from == "2019-02-03")
        Self.send(&f, .tick("a", false), .setCopyPast(true), tracker: Self.run)
        let changed = Flow.applied(Self.send(&f, .choosePast, tracker: Self.run))
        #expect(changed?.past == .workouts(["b", "c"]) && changed?.consent?.picked == ["b", "c"])
    }

    /// F17, and the copy step's own box for workouts (26 §4).
    @Test func whatAConsentKeepsF17() throws {
        let wider = HealthCase.workout.with {
            $0.copy?.picked = ["a"]
            $0.copy?.pastDone = "2026-09-01"
            $0.copy?.pastDeleted = ["b"]
            $0.copy?.pastCopiedAt = "2026-10-01T00:00:00.000Z"
            $0.tracker.scope = HealthCase.b
        }
        var f = try #require(wider.scopeStart(.unnecessary))
        let more = Flow.applied(Self.send(&f, .confirmCopy, tracker: wider.tracker))?.consent
        #expect(more?.picked == ["a"] && more?.pastDone == "2026-09-01" && more?.pastDeleted == ["b"] && more?.pastCopiedAt == "2026-10-01T00:00:00.000Z")
        #expect(more?.scope == HealthCase.b && more?.origin == .scope)

        func here(_ first: String?, _ picked: Set<String>, _ tracker: HealthTrackerFacts = Self.run, box: Bool = true) -> CopyConsent? {
            let isRun = tracker.sport != nil
            var f = Flow.flow(Flow.choice(isRun ? "workout-run" : "steps"), Flow.choice(isRun ? "workout-run" : "steps", .tracker))
            f.firstDayHere = first
            f.pickedHere = picked
            return Flow.applied(Self.send(&f, .next(request: .unnecessary), .setCopyPast(box), .confirmCopy, tracker: tracker))?.consent
        }
        let both = here("2026-12-05", ["a", "b"])
        #expect(both?.pastFrom == "2026-12-05" && both?.copyPast == true && both?.picked == ["a", "b"])
        let byName = here(nil, ["a"])
        #expect(byName?.copyPast == false && byName?.picked == ["a"])
        #expect(here("2026-12-05", ["a"], box: false)?.picked == nil)
        // Days have no names.
        #expect(here("2026-12-05", ["a"], HealthCase.facts())?.picked == nil)
    }

    /// What is chosen to be shown is never more than was agreed to be copied.
    @Test func theBoxIsForThisDevicesCopies() {
        // Kept on the device: its figures go nowhere.
        var f = Flow.flow(nil, Flow.choice("steps", .tracker))
        Self.send(&f, .next(request: .unnecessary, past: K.step()), .keepOnDevice)
        #expect(f.step == .history && f.pastBox == nil)
        Self.send(&f, .setRange(.all), .setCopyPast(true))
        let kept = Flow.applied(Self.send(&f, .choosePast))
        #expect(kept?.consent == nil && kept?.choice == Flow.choice("steps") && kept?.past == .days(.all))
        // A type that never leaves, though a consent were handed in.
        var g = Self.later(K.step(was: K.days(K.today)), preset: "restingHeartRate", held: K.consent())
        g.choice.destination = .tracker
        Self.send(&g, .setRange(.all), .setCopyPast(true))
        #expect(g.pastBox == nil)
        #expect(Flow.applied(Self.send(&g, .choosePast))?.consent == nil)
        // Copying off in this build.
        var h = Self.later(K.step(was: K.days("2025-12-27")), held: K.consent())
        Self.send(&h, .setRange(.all), .setCopyPast(true))
        #expect(Flow.applied(Self.send(&h, .choosePast, flags: HealthFlags(copying: false, minimumWordsVersion: 1)))?.consent == nil)
    }

    /// Another tracker took the sport while the list was read.
    @Test func aSportTakenMeanwhile() {
        var f = Self.runs()
        let taken = HealthCase.workout.with { $0.tracker.reader = HealthCase.otherReader; $0.tracker.readerName = "Long runs" }.tracker
        let effects = Self.send(&f, .choosePast, tracker: taken)
        #expect(f.step == .history && f.blocker?.hasPrefix("Long runs already fills in") == true && Flow.applied(effects) == nil)
        #expect(Flow.applied(Self.send(&f, .choosePast, tracker: Self.run)) != nil)
    }

    /// Open past midnight, it saves what it says.
    @Test func pastMidnight() {
        var f = Self.later(K.step(was: K.days("2025-12-26")))
        let later = JSDate.parse("2026-12-27T00:03:00.000Z", cal: K.cal)!
        let effects = [HealthFlowEvent.setRange(.year), .choosePast].map {
            f.send($0, now: later, cal: K.cal, locale: Units.enUS, tracker: HealthCase.facts(), flags: HealthCase.flags)
        }
        #expect(Flow.applied(effects[1])?.past == .days(.from("2025-12-27")))
    }
}
