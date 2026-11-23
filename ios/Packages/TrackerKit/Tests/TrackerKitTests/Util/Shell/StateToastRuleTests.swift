import Foundation
import Testing
import TrackerKit

/// 11 §2.10's `StateToast`, the rule of `effects/useStateToast.js`: while
/// the state holds, exactly one toast; a changed message replaces it; it
/// goes when the state goes; if its action ran and the state still holds,
/// it comes back.
///
/// The web has no check script for the hook (it needs React to run), so
/// these cases are read from its source, against a stand-in for
/// `ToastCenter`.
@Suite struct StateToastRuleTests {
    /// The toasts on screen: ids from 1, as `ToastCenter` hands them out.
    private struct Toasts {
        var up: [(id: Int, message: String)] = []
        var pushed = 0
        var dismissed: [Int] = []

        mutating func push(_ message: String) -> Int {
            pushed += 1
            up.append((pushed, message))
            return pushed
        }

        mutating func dismiss(_ id: Int) {
            dismissed.append(id)
            up.removeAll { $0.id == id }
        }

        func isShowing(_ id: Int) -> Bool {
            up.contains { $0.id == id }
        }
    }

    private static func update(_ rule: inout StateToastRule, _ toasts: inout Toasts, show: Bool, message: String) {
        // `isShowing` reads the toasts as they were when the pass began, as
        // the hook's `gone` is worked out before its effect runs.
        let before = toasts
        var after = toasts
        rule.update(show: show, message: message, isShowing: before.isShowing, push: { after.push($0) }, dismiss: { after.dismiss($0) })
        toasts = after
    }

    @Test func oneToastWhileTheStateHolds() {
        var rule = StateToastRule()
        var toasts = Toasts()
        // Nothing to say: nothing is pushed.
        Self.update(&rule, &toasts, show: false, message: "Signed out")
        #expect(toasts.up.isEmpty)
        #expect(rule.id == nil)
        // The state holds: one toast, however often the rule is asked.
        Self.update(&rule, &toasts, show: true, message: "Signed out")
        Self.update(&rule, &toasts, show: true, message: "Signed out")
        Self.update(&rule, &toasts, show: true, message: "Signed out")
        #expect(toasts.up.map(\.message) == ["Signed out"])
        #expect(toasts.pushed == 1)
        #expect(rule.id == 1)
        #expect(rule.shown == "Signed out")
        // The state goes: so does the toast.
        Self.update(&rule, &toasts, show: false, message: "Signed out")
        #expect(toasts.up.isEmpty)
        #expect(toasts.dismissed == [1])
        #expect(rule.id == nil)
        // And nothing more is dismissed after that.
        Self.update(&rule, &toasts, show: false, message: "Signed out")
        #expect(toasts.dismissed == [1])
    }

    @Test func aChangedMessageReplacesTheToast() {
        var rule = StateToastRule()
        var toasts = Toasts()
        Self.update(&rule, &toasts, show: true, message: "Sign in again so your changes can sync.")
        Self.update(&rule, &toasts, show: true, message: "Sign in again once you\u{2019}re back online.")
        #expect(toasts.up.map(\.message) == ["Sign in again once you\u{2019}re back online."])
        #expect(toasts.dismissed == [1])
        #expect(rule.id == 2)
        #expect(rule.shown == "Sign in again once you\u{2019}re back online.")
        // The words are compared as written: the same letters with a
        // combining accent are other words.
        Self.update(&rule, &toasts, show: true, message: "e\u{301}")
        Self.update(&rule, &toasts, show: true, message: "\u{E9}")
        #expect(toasts.pushed == 4)
        #expect(toasts.up.count == 1)
    }

    /// The toast's action runs and the toast goes. If the state still holds
    /// afterwards (Sign in could not start, Try again failed again) it comes
    /// back.
    @Test func itComesBackAfterItsActionRan() {
        var rule = StateToastRule()
        var toasts = Toasts()
        Self.update(&rule, &toasts, show: true, message: "Couldn\u{2019}t read your trackers.")
        // The host takes the toast down when its action is pressed.
        toasts.up.removeAll()
        Self.update(&rule, &toasts, show: true, message: "Couldn\u{2019}t read your trackers.")
        #expect(toasts.up.map(\.id) == [2])
        #expect(rule.id == 2)
        // Nothing was dismissed by the rule: the toast had gone by itself.
        #expect(toasts.dismissed.isEmpty)
        // Gone, and the state has gone too: nothing comes back.
        toasts.up.removeAll()
        Self.update(&rule, &toasts, show: false, message: "Couldn\u{2019}t read your trackers.")
        #expect(toasts.up.isEmpty)
        #expect(rule.id == nil)
        #expect(toasts.dismissed.isEmpty)
    }

    @Test func aGoneToastWithNewWordsIsPushedOnce() {
        var rule = StateToastRule()
        var toasts = Toasts()
        Self.update(&rule, &toasts, show: true, message: "a")
        toasts.up.removeAll()
        Self.update(&rule, &toasts, show: true, message: "b")
        #expect(toasts.up.map(\.message) == ["b"])
        // The gone toast is forgotten, not dismissed again.
        #expect(toasts.dismissed.isEmpty)
        #expect(toasts.pushed == 2)
    }

    @Test func endTakesTheToastDown() {
        var rule = StateToastRule()
        var toasts = Toasts()
        Self.update(&rule, &toasts, show: true, message: "a")
        rule.end(dismiss: { toasts.dismiss($0) })
        #expect(toasts.up.isEmpty)
        #expect(toasts.dismissed == [1])
        #expect(rule.id == nil)
        // With none up there is nothing to take down.
        rule.end(dismiss: { toasts.dismiss($0) })
        #expect(toasts.dismissed == [1])
        #expect(StateToastRule() == StateToastRule())
    }
}
