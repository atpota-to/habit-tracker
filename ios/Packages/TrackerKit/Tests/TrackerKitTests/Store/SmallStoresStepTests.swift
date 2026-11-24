import Foundation
import Testing
@testable import TrackerKit

/// The small stores beside the JS, one step at a time: every sequence of
/// `js-store-leaf-toasts.json`, `js-store-leaf-sync.json` and
/// `js-store-leaf-celebration.json`, with what toastStore.js, syncStore.js
/// and celebrationStore.js did at each step (Fixtures/README.md).
///
/// The timed two run on `ManualStoreTimers`, a clock the test moves as the
/// exporter moved the JS's, which is why this file imports the package
/// `@testable`: the stores take their timers through an initializer the app
/// does not have. The real timers are checked here too.
extension SmallStoresTests {
    // MARK: ToastCenter

    /// The toast a `push` step asks for, with only the arguments the JS was
    /// given, so the Swift defaults are the ones compared.
    @MainActor private static func push(_ step: JSStoreLeafFixture.Toasts.Step, on center: ToastCenter) throws -> Int {
        let message = try #require(step.message)
        let kind = try step.type.map { try #require(ToastKind(rawValue: $0)) }
        let ttl = step.ttl.map { Duration.milliseconds($0) }
        let action = step.action.map { ToastAction(label: $0) {} }
        switch (kind, step.ttlGiven, step.dismissible) {
        case let (kind?, true, dismissible?): return center.push(message, kind, ttl: ttl, action: action, dismissible: dismissible)
        case let (kind?, true, nil): return center.push(message, kind, ttl: ttl, action: action)
        case let (kind?, false, dismissible?): return center.push(message, kind, action: action, dismissible: dismissible)
        case let (kind?, false, nil): return center.push(message, kind, action: action)
        case let (nil, true, dismissible?): return center.push(message, ttl: ttl, action: action, dismissible: dismissible)
        case (nil, true, nil): return center.push(message, ttl: ttl, action: action)
        case let (nil, false, dismissible?): return center.push(message, action: action, dismissible: dismissible)
        case (nil, false, nil): return center.push(message, action: action)
        }
    }

    @MainActor @Test func theToastsAreUpAsLongAsTheJSHasThemUp() throws {
        let fixture: JSStoreLeafFixture.Toasts = try JSStoreLeafFixture.load("js-store-leaf-toasts")
        #expect(ToastCenter.actionTTL == .milliseconds(fixture.actionTTL))
        var rows = Mismatches()
        var kinds: Set<String> = []
        for sequence in fixture.sequences {
            let timers = ManualStoreTimers()
            let center = ToastCenter(timers: timers)
            for (n, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(n + 1) (\(step.do))"
                kinds.insert(step.do)
                switch step.do {
                case "push":
                    let id = try Self.push(step, on: center)
                    let shown = try #require(step.toast)
                    rows.check(id, try #require(step.id), "\(at): the id")
                    let toast = try #require(center.toasts.last)
                    rows.check(toast.id, id, "\(at): the last toast")
                    rows.checkText(toast.message, step.message, "\(at): its message")
                    rows.check(toast.kind.rawValue, shown.kind, "\(at): its kind")
                    rows.check(toast.dismissible, shown.dismissible, "\(at): dismissible")
                    rows.checkText(toast.action?.label, step.action, "\(at): its action")
                case "hold":
                    center.hold(try #require(step.id), try #require(step.held as Bool?))
                case "dismiss":
                    center.dismiss(try #require(step.id))
                case "advance":
                    timers.advance(by: .milliseconds(try #require(step.ms)))
                default:
                    Issue.record("\(at): a step this test does not know")
                }
                rows.check(center.toasts.map(\.id), step.up, "\(at): the toasts up")
                rows.check(step.up.allSatisfy { center.isShowing($0) } && !center.isShowing((step.up.max() ?? 0) + 50), true, "\(at): isShowing")
            }
        }
        rows.report("toastStore.js")
        #expect(kinds == ["push", "hold", "dismiss", "advance"])
        #expect(fixture.sequences.count >= 100)
    }

    /// The clock a toast keeps is cancelled with it: nothing is left
    /// waiting once every toast has gone, held or not.
    @MainActor @Test func aToastThatHasGoneLeavesNoTimer() {
        let timers = ManualStoreTimers()
        let center = ToastCenter(timers: timers)
        let a = center.push("a", ttl: .milliseconds(100))
        let b = center.push("b", ttl: .milliseconds(100), action: ToastAction(label: "Undo") {})
        let c = center.push("c", ttl: nil)
        #expect(timers.waiting == 2)                                            // none for the one with no ttl
        center.hold(a, true)
        #expect(timers.waiting == 1)                                            // held: its timer is stopped
        center.hold(a, false)
        #expect(timers.waiting == 2)
        center.dismiss(a)
        center.dismiss(b)
        center.dismiss(c)
        #expect(timers.waiting == 0)
        timers.advance(by: .seconds(60))
        #expect(center.toasts.isEmpty)
    }

    // MARK: SyncStatus

    @MainActor @Test func theSyncStateIsTheJSsAfterEachStep() throws {
        let fixture: JSStoreLeafFixture.Sync = try JSStoreLeafFixture.load("js-store-leaf-sync")
        #expect(SyncStatus.waitInterval == .milliseconds(fixture.waitMs))
        var rows = Mismatches()
        var waited = 0
        for sequence in fixture.sequences {
            let timers = ManualStoreTimers()
            let sync = SyncStatus(timers: timers)
            for (n, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(n + 1) (\(step.do))"
                switch step.do {
                case "set":
                    sync.set(online: step.online, pending: step.pending, syncing: step.syncing)
                case "advance":
                    timers.advance(by: .milliseconds(try #require(step.ms)))
                default:
                    Issue.record("\(at): a step this test does not know")
                }
                let state = JSStoreLeafFixture.Sync.State(online: sync.online, pending: sync.pending, syncing: sync.syncing, waited: sync.waited)
                rows.check(state, step.state, at)
                if step.state.waited { waited += 1 }
            }
        }
        rows.report("syncStore.js")
        #expect(waited > 50)
        #expect(fixture.sequences.count >= 100)
    }

    /// The wait is one timer, cancelled the moment the store is not busy.
    @MainActor @Test func theWaitIsOneTimer() {
        let timers = ManualStoreTimers()
        let sync = SyncStatus(timers: timers)
        sync.set(pending: 1)
        sync.set(pending: 2)
        sync.set(syncing: true)
        #expect(timers.waiting == 1)
        sync.set(pending: 0, syncing: false)
        #expect(timers.waiting == 0)
        sync.set(syncing: true)
        timers.advance(by: SyncStatus.waitInterval)
        #expect(sync.waited && timers.waiting == 0)
        sync.set(pending: 5)                                                    // waited already: no second wait
        #expect(timers.waiting == 0)
    }

    // MARK: CelebrationCenter

    @MainActor @Test func theCelebrationStateIsTheJSsAfterEachStep() throws {
        let fixture: JSStoreLeafFixture.Celebration = try JSStoreLeafFixture.load("js-store-leaf-celebration")
        var rows = Mismatches()
        var kinds: Set<String> = []
        for sequence in fixture.sequences {
            let center = CelebrationCenter()
            var releases: [@MainActor () -> Void] = []
            for (n, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(n + 1) (\(step.do))"
                kinds.insert(step.do)
                switch step.do {
                case "celebrate":
                    let id = center.celebrate(fixture.payloads[try #require(step.payload)])
                    rows.check(id, try #require(step.id), "\(at): the id")
                case "retract":
                    center.retract(step.id)
                case "clear":
                    center.clear()
                case "hold":
                    releases.append(center.hold())
                case "release":
                    releases[try #require(step.hold)]()
                default:
                    Issue.record("\(at): a step this test does not know")
                }
                let pending = step.state.pending.map { CelebrationCenter.Pending(id: $0.id, payload: fixture.payloads[$0.payload]) }
                rows.check(center.pending, pending, "\(at): pending")
                rows.check(center.held, step.state.held, "\(at): held")
                rows.check(center.retracted, step.state.retracted, "\(at): retracted")
            }
        }
        rows.report("celebrationStore.js")
        #expect(kinds == ["celebrate", "retract", "clear", "hold", "release"])
        #expect(fixture.sequences.count >= 100)
    }

    // MARK: The manual timers

    @MainActor private final class Ran {
        var order: [String] = []
    }

    /// The clock the manual timers keep, since the step tests stand on it:
    /// the earliest timer first, two for one moment in the order they were
    /// set, `now` the timer's own time while it runs, and a timer set by a
    /// timer runs in the same advance when its time is inside it.
    @MainActor @Test func theManualTimersRunInOrder() {
        let timers = ManualStoreTimers()
        let ran = Ran()
        _ = timers.after(.milliseconds(30)) { ran.order.append("c at \(timers.now)") }
        _ = timers.after(.milliseconds(10)) {
            ran.order.append("a at \(timers.now)")
            _ = timers.after(.milliseconds(5)) { ran.order.append("a2 at \(timers.now)") }
        }
        _ = timers.after(.milliseconds(10)) { ran.order.append("b at \(timers.now)") }
        let never = timers.after(.milliseconds(20)) { ran.order.append("never") }
        never.cancel()
        timers.advance(by: .milliseconds(9))
        #expect(ran.order.isEmpty && timers.now == .milliseconds(9))
        timers.advance(by: .milliseconds(100))
        let ms = { (n: Int) in "\(Duration.milliseconds(n))" }
        #expect(ran.order == ["a at \(ms(10))", "b at \(ms(10))", "a2 at \(ms(15))", "c at \(ms(30))"])
        #expect(timers.now == .milliseconds(109) && timers.waiting == 0)
    }
}

/// The real timers (`SystemStoreTimers`), with the suite's other cases that
/// count real milliseconds. Nothing here says a timer runs promptly: a test
/// waits until it has, for as long as a busy machine needs.
extension SmallStoresTests.RealTime {
    @MainActor private final class Ran {
        var order: [String] = []
        var at: [String: Duration] = [:]
    }

    /// Waits, a few milliseconds at a time, until `done` or ten minutes: in
    /// a whole parallel run on a shared machine the main actor can be busy
    /// with other suites for two minutes and more (unit 3e saw a 124-second
    /// stall), and a passing wait returns as soon as `done` holds.
    @MainActor private static func until(_ done: () -> Bool) async {
        let give = ContinuousClock.now + .seconds(600)
        while !done(), ContinuousClock.now < give {
            await sleep(5)
        }
    }

    /// `setTimeout`: the body runs once, on the main actor, never inside
    /// the call and never before its time; a cancelled timer never runs;
    /// and of two timers the one set for the earlier time runs first.
    @MainActor @Test func aRealTimerRunsOnceAfterItsDelayUnlessItIsCancelled() async {
        let timers = SystemStoreTimers()
        let ran = Ran()
        let start = timers.now
        func note(_ name: String) {
            MainActor.assertIsolated()
            ran.order.append(name)
            ran.at[name] = timers.now - start
        }
        let never = timers.after(.seconds(30)) { note("never") }
        // Longer than can be counted in nanoseconds, and shorter than one.
        let forever = timers.after(.seconds(Int64.max / 4)) { note("forever") }
        _ = timers.after(.nanoseconds(1) / 1000) { note("at once") }
        _ = timers.after(.milliseconds(60)) { note("later") }
        _ = timers.after(.milliseconds(20)) { note("quick") }
        _ = timers.after(.zero) { note("now") }
        _ = timers.after(.milliseconds(-5)) { note("before now") }
        let cancelled = timers.after(.milliseconds(20)) { note("cancelled") }
        #expect(ran.order.isEmpty, "nothing runs inside the call")
        cancelled.cancel()
        cancelled.cancel()                                                      // twice is once
        await Self.until { ran.order.count >= 5 }
        #expect(ran.order.sorted() == ["at once", "before now", "later", "now", "quick"])
        #expect(ran.order.suffix(2) == ["quick", "later"], "the earlier time first: \(ran.order)")
        #expect((ran.at["quick"] ?? .zero) >= .milliseconds(20) && (ran.at["later"] ?? .zero) >= .milliseconds(60), "never before its time")
        never.cancel()
        forever.cancel()
        await Self.sleep(40)
        #expect(ran.order.count == 5, "each ran once, and the cancelled ones not at all")
        #expect(timers.now - start >= .milliseconds(100))
    }

    /// A timer's time is fixed when it is set: one set just before the main
    /// actor is kept busy past that time runs as soon as the main actor is
    /// free, not its whole delay after that. And one cancelled on the main
    /// actor after its time has come, before the main actor has got to it,
    /// does not run: what `clearTimeout` promises, and what keeps a toast
    /// held in its last moment up.
    @MainActor @Test func aRealTimersTimeIsFixedWhenItIsSet() async {
        let timers = SystemStoreTimers()
        let ran = Ran()
        let start = timers.now
        _ = timers.after(.milliseconds(200)) {
            ran.order.append("kept")
            ran.at["kept"] = timers.now - start
        }
        let late = timers.after(.milliseconds(200)) { ran.order.append("cancelled late") }
        // Keep the main actor to ourselves until the timers' time is past.
        let busy = ContinuousClock.now + .milliseconds(250)
        while ContinuousClock.now < busy {}
        late.cancel()
        #expect(ran.order.isEmpty)
        await Self.until { !ran.order.isEmpty }
        let at = ran.at["kept"] ?? .zero
        #expect(at >= .milliseconds(250) && at < .milliseconds(450), "ran \(at) after it was set: its 200 ms were counted from then, not from when the main actor was free")
        await Self.sleep(40)
        #expect(ran.order == ["kept"])
    }

    private final class Held {}

    /// A timer keeps itself until it has run or been cancelled, whether or
    /// not its caller keeps the handle, and then lets its body go; one set
    /// for a time that never comes keeps nothing.
    @MainActor @Test func aRealTimerKeepsItselfUntilItHasRunOrIsCancelled() async {
        let timers = SystemStoreTimers()
        let ran = Ran()
        weak var runBody: Held?
        weak var cancelledBody: Held?
        weak var neverBody: Held?
        weak var pastDispatchBody: Held?
        do {
            let run = Held(), cancelled = Held(), never = Held(), pastDispatch = Held()
            runBody = run
            cancelledBody = cancelled
            neverBody = never
            pastDispatchBody = pastDispatch
            _ = timers.after(.milliseconds(10)) {
                _ = run
                ran.order.append("dropped")
            }
            timers.after(.milliseconds(10)) {
                _ = cancelled
                ran.order.append("cancelled")
            }.cancel()
            _ = timers.after(.seconds(Int64.max / 4)) {
                _ = never
                ran.order.append("never")
            }
            // Nanoseconds that can be counted, from a moment past any that
            // dispatch names (it reads one as never).
            _ = timers.after(.seconds(9_000_000_000)) {
                _ = pastDispatch
                ran.order.append("past dispatch")
            }
        }
        #expect(neverBody == nil && pastDispatchBody == nil, "a time that never comes holds nothing")
        await Self.until { !ran.order.isEmpty && runBody == nil && cancelledBody == nil }
        #expect(ran.order == ["dropped"], "a timer runs with its handle let go")
        #expect(runBody == nil && cancelledBody == nil, "once run or cancelled, a timer lets its body go")
    }
}
