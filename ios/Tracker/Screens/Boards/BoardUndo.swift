// The board's one "Removed Mood · Undo" toast (docs/ios/port/
// 12-screens-trackers.md §5.3; `undoToast.js`). A sheet that opens over the
// board takes it away, since on a phone it would lie over the sheet's last
// lines. The router keeps it, so it is still known after a turn on the list.

import TrackerKit

@MainActor final class BoardUndo {
    private var held = HeldUndo()

    /// Holds the toast just shown; the one before it goes.
    func hold(_ toast: Int, in toasts: ToastCenter) {
        if let last = held.hold(toast) { toasts.dismiss(last) }
    }

    /// Takes it away, if it is still up.
    func drop(from toasts: ToastCenter) {
        if let toast = held.drop() { toasts.dismiss(toast) }
    }

    /// Another account: its toasts have gone already.
    func letGo() { _ = held.drop() }
}
