// app/effects/useStateToast.js (11 §2.10): a toast that stands for a state
// and not for an event (signed out; the first load failed).
//
// While the state holds, exactly one toast with no close button stays up. A
// changed message replaces it (the reason changed). It goes when the state
// does. Its action runs and the toast goes, so if the state still holds
// afterwards (Sign in could not start, Try again failed again) it comes
// back: the toast never leaves a person without the way forward.
//
// This is the rule alone. The app's `StateToast` keeps one of these per
// prompt and calls `update` whenever the state, the message or the toasts
// on screen change, handing it `ToastCenter`'s `isShowing`, `push` and
// `dismiss`. The toast is pushed to stay (no ttl) and not to be dismissed
// by hand.

public struct StateToastRule: Sendable, Equatable {
    /// The id of the toast that stands for the state, when one is up.
    public private(set) var id: Int?
    /// The words that toast was pushed with.
    public private(set) var shown: String?

    public init() {}

    /// One pass of the effect.
    ///
    /// - `isShowing` says whether the toast with an id is still on screen.
    ///   One that has gone (its action ran, something else took it down) is
    ///   forgotten first, so it is pushed again while `show` holds.
    /// - `push` puts the toast up with these words and answers its id.
    /// - `dismiss` takes a toast down.
    public mutating func update(show: Bool, message: String, isShowing: (Int) -> Bool, push: (String) -> Int, dismiss: (Int) -> Void) {
        if let current = id, !isShowing(current) { id = nil }
        // A changed message replaces the toast.
        if show, let current = id, !same(shown, message) {
            dismiss(current)
            id = nil
        }
        if show, id == nil {
            id = push(message)
            shown = message
        } else if !show, let current = id {
            dismiss(current)
            id = nil
        }
    }

    /// The prompt is going away for good: take its toast down.
    public mutating func end(dismiss: (Int) -> Void) {
        if let current = id { dismiss(current) }
        id = nil
    }

    /// JS `!==` on the words: by code unit.
    private func same(_ a: String?, _ b: String) -> Bool {
        guard let a else { return false }
        return JSText.utf8Equal(a, b)
    }
}
