// state/toastStore.js (00 §3.12, 02 §3.8): the app's toasts.
//
// For now this file holds only the two value types a toast is made of,
// which Phase 2's utils name (05's `EntryActions.deleteEntry` hands them to
// its toast closure) (unit 2w). K3.3 adds `ToastCenter` itself, the store
// that shows, holds and dismisses them.

/// A toast's `type`: `info` is a plain notice and the default, `success` a
/// confirmation, `error` a failure.
public enum ToastKind: String, Sendable {
    case info, success, error
}

/// A toast's trailing button (Undo, See it): its label and what it does.
public struct ToastAction: Sendable {
    public let label: String
    public let perform: @MainActor @Sendable () -> Void

    public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) {
        self.label = label
        self.perform = perform
    }
}
