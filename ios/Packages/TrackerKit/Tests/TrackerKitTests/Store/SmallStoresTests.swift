// The small stores (docs/ios/port/02-store.md §1.17, §2.24, §3.8, vectors
// §5.22; check-shell's "toastStore", "syncStore · waited" and
// "celebrationStore · retractCelebration"). Time is a clock the tests move,
// so every wait is exact; `realTime` runs the device's own timers once.

import Foundation
import Observation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct SmallStoresTests {
    /// Whether `body` publishes a change to what `read` reads.
    private func publishes(_ read: () -> Void, _ body: () -> Void) -> Bool {
        let changed = Mutex(false)
        withObservationTracking(read) { changed.withLock { $0 = true } }
        body()
        return changed.withLock { $0 }
    }

    // MARK: Toasts

    /// `[1 leaving, 2]` as `["1 leaving", "2"]`.
    private func list(_ toasts: ToastCenter) -> [String] {
        toasts.toasts.map { $0.leaving ? "\($0.id) leaving" : "\($0.id)" }
    }

    private let undo = ToastAction(label: "Undo") {}

    @Test func toastIdsAndWords() {
        let toasts = ToastCenter(timers: ManualStoreTimers())
        #expect(toasts.push("Saved") == 1)
        #expect(toasts.push("Gone", .error, action: undo) == 2)
        #expect(toasts.push("Signed out", .success, ttl: nil, dismissible: false) == 3)
        #expect(toasts.toasts.map(\.message) == ["Saved", "Gone", "Signed out"])
        #expect(toasts.toasts.map(\.kind) == [.info, .error, .success])
        #expect(toasts.toasts.map(\.dismissible) == [true, true, false])
        #expect(toasts.toasts.map { $0.action?.label } == [nil, "Undo", nil])
        #expect(ToastKind.success.rawValue == "success")
        #expect(ToastCenter.actionTTL == .milliseconds(8000) && ToastCenter.leaveInterval == .milliseconds(160))
    }

    @Test func toastLifetimes() {
        let timers = ManualStoreTimers()
        let toasts = ToastCenter(timers: timers)
        let withAction = toasts.push("Removed", action: undo)         // at least 8000 ms
        let long = toasts.push("Removed", ttl: .milliseconds(10_000), action: undo)
        let stays = toasts.push("Signed out", ttl: nil)
        let zero = toasts.push("Offline", ttl: .zero, action: undo)   // an action gives it no clock
        let plain = toasts.push("Saved")                              // 3500 ms
        timers.advance(ms: 3499)
        #expect(toasts.isShowing(plain))
        timers.advance(ms: 1)
        #expect(!toasts.isShowing(plain) && toasts.isShowing(withAction))
        timers.advance(ms: 4499)
        #expect(toasts.isShowing(withAction))
        timers.advance(ms: 1)
        #expect(!toasts.isShowing(withAction) && toasts.isShowing(long))
        timers.advance(ms: 2000)
        #expect(!toasts.isShowing(long))
        timers.advance(by: .seconds(86_400))
        #expect(toasts.isShowing(stays) && toasts.isShowing(zero) && list(toasts) == ["3", "4"])
        #expect(timers.count == 0)
        toasts.dismiss(stays)
        #expect(list(toasts) == ["3 leaving", "4"])
        timers.advance(ms: 160)
        #expect(list(toasts) == ["4"])
    }

    /// check-shell: a new toast takes the place of an earlier one that only
    /// confirmed; what asks something of you stays.
    @Test func oneConfirmationAtATime() {
        let toasts = ToastCenter(timers: ManualStoreTimers())
        let untimed = toasts.push("Offline", ttl: .zero)
        let first = toasts.push("Logged 2 glasses of Water", .success, ttl: .milliseconds(2500))
        #expect(toasts.isShowing(first) && toasts.isShowing(untimed))
        let undone = toasts.push("Deleted the entry", ttl: .milliseconds(2500), action: undo)
        #expect(!toasts.isShowing(first) && toasts.isShowing(undone), "an Undo takes its place as well")
        let failed = toasts.push("Couldn’t save", .error, ttl: .milliseconds(2500))
        let stays = toasts.push("Signed out", ttl: .milliseconds(2500), dismissible: false)
        let second = toasts.push("Logged 3 glasses of Water", .success, ttl: .milliseconds(2500))
        let third = toasts.push("Goal reached · Water", .success, ttl: .milliseconds(4000))
        #expect(!toasts.isShowing(second) && toasts.isShowing(third), "only the newest confirmation")
        #expect([untimed, undone, failed, stays].allSatisfy(toasts.isShowing))
    }

    /// What says that something is gone stands beside whatever is up.
    @Test func aLossIsNeverReplaced() {
        let timers = ManualStoreTimers()
        let toasts = ToastCenter(timers: timers)
        let stopped = toasts.push("Water no longer uses Apple Health.", .success)
        let one = toasts.push("Removed 58 from Apple Health.", .success, tellsOfLoss: true)
        let two = toasts.push("Removed 2 from Apple Health.", .success, tellsOfLoss: true)
        #expect([stopped, one, two].allSatisfy(toasts.isShowing))
        let logged = toasts.push("Logged 2 glasses of Water", .success)
        #expect(!toasts.isShowing(stopped) && [one, two, logged].allSatisfy(toasts.isShowing))
        timers.advance(by: .milliseconds(3500))
        #expect(![one, two, logged].contains(where: toasts.isShowing), "each goes in its own time")
    }

    /// PR #167, as §5.22 gives it.
    @Test func toastLeaving() {
        let timers = ManualStoreTimers()
        let toasts = ToastCenter(timers: timers)
        let b = toasts.push("b", action: undo)
        let a = toasts.push("a")
        #expect(list(toasts) == ["1", "2"])
        #expect(publishes({ _ = toasts.toasts }) { toasts.dismiss(a) })
        #expect(list(toasts) == ["1", "2 leaving"] && !toasts.isShowing(a) && toasts.isShowing(b))
        #expect(!publishes({ _ = toasts.toasts }) {
            toasts.dismiss(a)
            toasts.dismiss(999)
        }, "leaving already, or unknown: nothing changes")
        timers.advance(ms: 120)
        #expect(list(toasts) == ["1", "2 leaving"])
        timers.advance(ms: 80)
        #expect(list(toasts) == ["1"])

        let c = toasts.push("c", ttl: .milliseconds(40))
        timers.advance(ms: 60)
        #expect(list(toasts) == ["1", "3 leaving"] && !toasts.isShowing(c))
        timers.advance(ms: 180)
        #expect(list(toasts) == ["1"])
        #expect(toasts.push("d") == 4)
    }

    /// check-shell: a toast waits while held, and an action buys time.
    @Test func toastHolds() {
        let timers = ManualStoreTimers()
        let toasts = ToastCenter(timers: timers)
        let a = toasts.push("Saved", ttl: .milliseconds(40))
        toasts.hold(a, true)
        timers.advance(ms: 90)
        #expect(toasts.isShowing(a), "held, it outlives its ttl")
        toasts.hold(a, false)
        timers.advance(ms: 39)
        #expect(toasts.isShowing(a), "let go, it has the 40 ms it had left")
        timers.advance(ms: 1)
        #expect(!toasts.isShowing(a))

        let b = toasts.push("Unblocked @sam.", ttl: .milliseconds(40), action: undo)
        timers.advance(ms: 90)
        #expect(toasts.isShowing(b))
        toasts.dismiss(b)
        #expect(!toasts.isShowing(b), "dismissed, it goes at once")
        toasts.dismiss(b)
        toasts.hold(b, true)
        toasts.hold(b, false)
        #expect(!toasts.isShowing(b))
        timers.advance(ms: 200)
        #expect(toasts.toasts.isEmpty && timers.count == 0)

        let c = toasts.push("Signed out", ttl: .zero)
        toasts.hold(c, true)
        toasts.hold(c, false)
        timers.advance(ms: 20)
        #expect(toasts.isShowing(c) && timers.count == 0, "ttl 0 has no timer to run")
    }

    /// Two holds take up what was left each time, and the same hold twice, or
    /// letting go one never held, changes nothing.
    @Test func toastHeldTwice() {
        let timers = ManualStoreTimers()
        let toasts = ToastCenter(timers: timers)
        let a = toasts.push("Saved", ttl: .milliseconds(100))
        toasts.hold(a, false)
        timers.advance(ms: 30)
        toasts.hold(a, true)
        toasts.hold(a, true)
        timers.advance(ms: 500)
        toasts.hold(a, false)           // 70 left
        timers.advance(ms: 50)
        toasts.hold(a, true)            // 20 left
        timers.advance(ms: 500)
        #expect(toasts.isShowing(a))
        toasts.hold(a, false)
        timers.advance(ms: 19)
        #expect(toasts.isShowing(a))
        timers.advance(ms: 1)
        #expect(!toasts.isShowing(a))

        // Dismissed while held: it leaves, and letting go doesn't bring it back.
        let b = toasts.push("Saved", ttl: .milliseconds(100))
        toasts.hold(b, true)
        toasts.dismiss(b)
        toasts.hold(b, false)
        timers.advance(ms: 160)
        #expect(!toasts.toasts.contains { $0.id == b } && timers.count == 0)
    }

    /// P9.1: an account change takes every toast down at once.
    @Test func toastClear() {
        let timers = ManualStoreTimers()
        let toasts = ToastCenter(timers: timers)
        toasts.push("a")
        toasts.push("b", action: undo)
        toasts.push("c", ttl: nil)
        toasts.dismiss(1)
        toasts.hold(2, true)
        toasts.clear()
        #expect(toasts.toasts.isEmpty && timers.count == 0)
        toasts.hold(2, false)
        #expect(timers.count == 0)
        #expect(!publishes({ _ = toasts.toasts }) { toasts.clear() })
        #expect(toasts.push("d") == 4, "ids run on")
    }

    @Test func toastActionRuns() {
        let toasts = ToastCenter(timers: ManualStoreTimers())
        let ran = Mutex(0)
        toasts.push("Removed", action: ToastAction(label: "Undo") { ran.withLock { $0 += 1 } })
        toasts.toasts[0].action?.perform()
        #expect(ran.withLock { $0 } == 1)
    }

    // MARK: Sync

    /// check-shell "syncStore · waited".
    @Test func syncWaited() {
        let timers = ManualStoreTimers()
        let sync = SyncStatus(timers: timers)
        #expect(sync.online && sync.pending == 0 && !sync.syncing && !sync.waited)
        #expect(SyncStatus.waitInterval == .milliseconds(3000))
        sync.set(pending: 0, syncing: false)
        #expect(!sync.waited)
        sync.set(pending: 1)
        #expect(!sync.waited)
        sync.set(pending: 0)
        #expect(!sync.waited && timers.count == 0, "synced in a moment: never says so")
        timers.advance(ms: 5000)
        #expect(!sync.waited)

        sync.set(pending: 1)
        sync.set(syncing: true)
        sync.set(online: false)
        timers.advance(ms: 3050)
        #expect(sync.waited && !sync.online && sync.pending == 1 && sync.syncing)
        sync.set(online: true, pending: 0, syncing: false)
        #expect(!sync.waited && sync.online && sync.pending == 0 && !sync.syncing)
    }

    /// A busy spell is timed from its first busy moment, however it goes on;
    /// a break starts it over.
    @Test func syncSpells() {
        let timers = ManualStoreTimers()
        let sync = SyncStatus(timers: timers)
        sync.set(pending: 1)
        timers.advance(ms: 2000)
        sync.set(pending: 3)
        sync.set(pending: 0, syncing: true)
        timers.advance(ms: 999)
        #expect(!sync.waited)
        timers.advance(ms: 1)
        #expect(sync.waited, "3000 ms from the first")
        sync.set(pending: 2)
        #expect(sync.waited && timers.count == 0, "still busy: still waited, no second wait")
        sync.set(pending: 0, syncing: false)
        #expect(!sync.waited)

        sync.set(pending: 1)
        timers.advance(ms: 2999)
        sync.set(pending: 0)
        sync.set(pending: 1)
        timers.advance(ms: 2999)
        #expect(!sync.waited)
        timers.advance(ms: 1)
        #expect(sync.waited)

        sync.set(online: false, pending: 0)
        #expect(!sync.waited, "offline alone is not busy")
        #expect(!publishes({ _ = (sync.online, sync.pending, sync.syncing, sync.waited) }) {
            sync.set(online: false, pending: 0, syncing: false)
        })
    }

    // MARK: Celebrations

    @Test func celebrationHolds() {
        let center = CelebrationCenter()
        let release = center.hold()
        #expect(center.held)
        #expect(center.celebrate(["title": "a"]) == 1)
        #expect(center.celebrate(["title": "b"]) == 2)
        #expect(center.pending == nil)
        release()
        #expect(center.pending == .init(id: 2, payload: ["title": "b"]) && !center.held, "only the newest is said")
        center.clear()
        release()
        #expect(!center.held && center.pending == nil, "released twice is released once")

        let outer = center.hold()
        let inner = center.hold()
        center.celebrate(["title": "c"])
        inner()
        inner()
        #expect(center.held && center.pending == nil, "one of two is still out")
        outer()
        #expect(!center.held && center.pending?.id == 3)

        // What was pending before the hold is still said after it.
        let again = center.hold()
        #expect(center.pending?.id == 3 && center.held)
        again()
        #expect(center.pending?.id == 3)
    }

    /// check-shell "celebrationStore · retractCelebration".
    @Test func celebrationRetracted() {
        let center = CelebrationCenter()
        let a = center.celebrate(["title": "Goal reached · Stretch", "kind": "goal"])
        center.retract(a)
        #expect(center.pending == nil && center.retracted == nil, "not said yet: dropped")
        let b = center.celebrate(["title": "Goal reached · Water", "kind": "goal"])
        center.clear()
        center.retract(b)
        #expect(center.retracted == b, "already said: its toast comes down")
        let release = center.hold()
        let c = center.celebrate(["title": "Project complete", "kind": "project"])
        center.retract(c)
        release()
        #expect(center.pending == nil && !center.held, "held and taken back: never said")
        center.retract(nil)
        #expect(center.retracted == b)
    }

    /// P9.1: nothing of the account left is said to the next; the screens'
    /// holds stay.
    @Test func celebrationReset() {
        let center = CelebrationCenter()
        let a = center.celebrate(["title": "a"])
        center.clear()
        center.retract(a)
        center.celebrate(["title": "b"])
        let release = center.hold()
        center.celebrate(["title": "c"])
        center.reset()
        #expect(center.pending == nil && center.retracted == nil && center.held)
        release()
        #expect(center.pending == nil && !center.held, "the deferred one went too")
        #expect(center.celebrate(["title": "d"]) == 4)
    }

    // MARK: First run's replay

    @Test func onboarding() {
        let onboarding = OnboardingState()
        #expect(!onboarding.open)
        onboarding.show()
        #expect(onboarding.open)
        onboarding.close()
        #expect(!onboarding.open)
    }

    // MARK: The device's timers

    /// The same stores on real time, once. The wait is only how long until it
    /// is called a failure: a thousand tests share the main actor with it, and
    /// on a busy machine they take most of a minute.
    @Test func realTime() async throws {
        let toasts = ToastCenter()
        let gone = toasts.push("Saved", ttl: .milliseconds(20))
        let kept = toasts.push("Signed out", ttl: nil)
        let dismissed = toasts.push("Removed", ttl: .milliseconds(30))
        toasts.hold(dismissed, true)
        let end = ContinuousClock.now + .seconds(180)
        while toasts.toasts.contains(where: { $0.id == gone }), ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!toasts.isShowing(gone) && !toasts.toasts.contains { $0.id == gone })
        #expect(toasts.isShowing(kept) && toasts.isShowing(dismissed), "held, it is still up")
        toasts.clear()
        #expect(toasts.toasts.isEmpty)

        let timers = SystemStoreTimers()
        let fired = Mutex<[String]>([])
        let first = timers.now
        let cancelled = timers.after(.milliseconds(5)) { fired.withLock { $0.append("cancelled") } }
        cancelled.cancel()
        _ = timers.after(.milliseconds(40)) { fired.withLock { $0.append("later") } }
        _ = timers.after(.zero) { fired.withLock { $0.append("now") } }
        while fired.withLock({ $0.count }) < 2, ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        #expect(fired.withLock { $0.sorted() } == ["later", "now"], "the cancelled one never fires")
        #expect(timers.now - first >= .milliseconds(40))
    }
}
