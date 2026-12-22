// A toast that stands for a state rather than an event, and the two the app
// shows (docs/ios/port/11-screens-home-checkin.md §2.10;
// `src/app/effects/useStateToast.js`, `SignInPrompt.jsx`,
// `LoadErrorPrompt.jsx`). While the state holds one toast with no close stays
// up; it goes when the state does. Its action runs and the toast goes, so if
// the state still holds afterwards it comes back: it never leaves anyone
// without the way forward.

import Foundation

public struct StateToastRule: Sendable, Hashable {
    /// What to do with the toast now. `replace` takes the shown one down and
    /// puts the new words up.
    public enum Step: Sendable, Hashable {
        case keep, push, replace, dismiss
    }

    /// The words of the toast up now; nil when none is.
    public private(set) var shown: String?

    public init() {}

    /// Called when the state, its words or the toast's own presence change.
    /// `isUp`: the toast last pushed is still on screen (a toast whose action
    /// ran, or that anything else took down, is not). The caller does what the
    /// step says; a push is sticky (`ttl` 0) and not dismissible.
    public mutating func step(show: Bool, message: String, isUp: Bool) -> Step {
        if !isUp { shown = nil }
        guard show else {
            defer { shown = nil }
            return shown == nil ? .keep : .dismiss
        }
        guard let words = shown else {
            shown = message
            return .push
        }
        if JSText.utf8Equal(words, message) { return .keep }
        shown = message
        return .replace
    }
}

/// What a state toast says: its words, whether it is an error, and its
/// action's label.
public struct StateToast: Sendable, Hashable {
    public let message: String
    /// The error look; otherwise a plain message.
    public let isError: Bool
    /// nil: there is nothing to press.
    public let action: String?

    public init(message: String, isError: Bool, action: String?) {
        self.message = message
        self.isError = isError
        self.action = action
    }
}

/// `SignInPrompt`: the session ended. Nothing is lost: what was changed waits
/// on this device.
public enum SignInPrompt {
    public static func isShown(isAuthenticated: Bool, needsSignIn: Bool) -> Bool { isAuthenticated && needsSignIn }

    /// `reason` is 03's `signInReason`: `expired`, `reauth` or `scope`; any
    /// other reads as `expired`. Offline there is no action: signing in needs
    /// the network.
    public static func toast(reason: String?, online: Bool) -> StateToast {
        guard online else {
            return StateToast(message: "You’ve been signed out. Sign in again once you’re back online. Your changes are kept on this device.",
                              isError: false, action: nil)
        }
        let words = switch reason {
        case "reauth": "Sign in again so your changes can sync. They are kept on this device until then."
        case "scope": "Sign in once more so the app can save your changes. They are kept on this device until then."
        default: "You’ve been signed out. Your changes are kept on this device until you sign in again."
        }
        return StateToast(message: words, isError: false, action: "Sign in")
    }
}

/// `LoadErrorPrompt`: the first load failed and no screen says so itself.
public enum LoadErrorPrompt {
    /// How long the state holds before the toast, so a screen's own card is
    /// seen first and the toast never flashes up.
    public static let delay: Duration = .milliseconds(120)

    /// With the session ended `SignInPrompt` is the way forward and this one
    /// stays away. `cardShown`: a screen draws its own card.
    public static func isShown(isAuthenticated: Bool, needsSignIn: Bool, status: LoadStatus, retrying: Bool,
                               cardShown: Bool) -> Bool {
        isAuthenticated && !needsSignIn && status == .error && !retrying && !cardShown
    }

    public static func toast(online: Bool) -> StateToast {
        online
            ? StateToast(message: "Couldn’t read your trackers from your account. Anything you change is kept on this device.",
                         isError: true, action: "Try again")
            : StateToast(message: "Your trackers load when you’re back online. Anything you change is kept on this device.",
                         isError: false, action: nil)
    }
}
