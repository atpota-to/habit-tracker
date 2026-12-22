// StateToastRule and the two toasts that stand for a state
// (docs/ios/port/11-screens-home-checkin.md §2.10; `effects/useStateToast.js`,
// `SignInPrompt.jsx`, `LoadErrorPrompt.jsx`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct StateToastRuleTests {
    /// The steps for a run of (state holds, words, toast still up).
    private func steps(_ run: [(Bool, String, Bool)]) -> (steps: [StateToastRule.Step], shown: [String?]) {
        var rule = StateToastRule()
        var steps: [StateToastRule.Step] = [], shown: [String?] = []
        for (show, message, isUp) in run {
            steps.append(rule.step(show: show, message: message, isUp: isUp))
            shown.append(rule.shown)
        }
        return (steps, shown)
    }

    @Test func itStaysWhileTheStateHolds() {
        let run = steps([(false, "a", false), (true, "a", false), (true, "a", true), (true, "b", true), (false, "b", true),
                         (false, "b", false)])
        #expect(run.steps == [.keep, .push, .keep, .replace, .dismiss, .keep])
        #expect(run.shown == [nil, "a", "a", "b", nil, nil])
    }

    /// Its action ran and it went; the state still holds, so it comes back.
    @Test func itComesBack() {
        let run = steps([(true, "a", false), (true, "a", false), (true, "b", false),
                         // It went just as the state ended: nothing to take down.
                         (false, "b", false), (true, "b", false)])
        #expect(run.steps == [.push, .push, .push, .keep, .push])
    }

    // MARK: SignInPrompt

    @Test func signedOut() {
        let expired = "You’ve been signed out. Your changes are kept on this device until you sign in again."
        let rows: [(String?, String)] = [
            ("expired", expired), (nil, expired), ("other", expired),
            ("reauth", "Sign in again so your changes can sync. They are kept on this device until then."),
            ("scope", "Sign in once more so the app can save your changes. They are kept on this device until then."),
        ]
        for (reason, words) in rows {
            #expect(SignInPrompt.toast(reason: reason, online: true) == StateToast(message: words, isError: false, action: "Sign in"))
            #expect(SignInPrompt.toast(reason: reason, online: false) == StateToast(
                message: "You’ve been signed out. Sign in again once you’re back online. Your changes are kept on this device.",
                isError: false, action: nil))
        }
        #expect(SignInPrompt.isShown(isAuthenticated: true, needsSignIn: true))
        #expect(!SignInPrompt.isShown(isAuthenticated: false, needsSignIn: true))
        #expect(!SignInPrompt.isShown(isAuthenticated: true, needsSignIn: false))
    }

    // MARK: LoadErrorPrompt

    @Test func theFirstLoadFailed() {
        func shown(auth: Bool = true, needsSignIn: Bool = false, status: LoadStatus = .error, retrying: Bool = false,
                   card: Bool = false) -> Bool {
            LoadErrorPrompt.isShown(isAuthenticated: auth, needsSignIn: needsSignIn, status: status, retrying: retrying, cardShown: card)
        }
        #expect(shown())
        #expect(!shown(auth: false))
        #expect(!shown(needsSignIn: true), "SignInPrompt is the way forward")
        #expect(!shown(status: .ready) && !shown(status: .loading) && !shown(status: .idle))
        #expect(!shown(retrying: true))
        #expect(!shown(card: true), "a screen says it")
        #expect(LoadErrorPrompt.toast(online: true) == StateToast(
            message: "Couldn’t read your trackers from your account. Anything you change is kept on this device.",
            isError: true, action: "Try again"))
        #expect(LoadErrorPrompt.toast(online: false) == StateToast(
            message: "Your trackers load when you’re back online. Anything you change is kept on this device.",
            isError: false, action: nil))
        #expect(LoadErrorPrompt.delay == .milliseconds(120))
    }
}
