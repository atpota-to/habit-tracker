// Says a celebration (docs/ios/port/11-screens-home-checkin.md §2.11;
// `src/app/effects/Celebration.jsx`): two small taps and a toast, once each. One
// taken back after it was said takes its toast with it, so "Goal reached" never
// stands beside "A change couldn't be saved and was reverted."

import Observation
import TrackerKit

@MainActor final class CelebrationEffect {
    private let celebrations: CelebrationCenter
    private let toasts: ToastCenter
    private let feel: () -> Void
    private var handled: Int?
    /// The last one said, and its toast.
    private var shown: (id: Int, toast: Int)?

    /// - Parameter feel: the haptic.
    init(celebrations: CelebrationCenter, toasts: ToastCenter, feel: @escaping () -> Void = { Haptics.fire(.celebrate) }) {
        self.celebrations = celebrations
        self.toasts = toasts
        self.feel = feel
    }

    func run() async {
        let celebrations = celebrations
        for await (pending, retracted) in Observations({ (celebrations.pending, celebrations.retracted) }) {
            read(pending: pending, retracted: retracted)
        }
    }

    func read(pending: CelebrationCenter.Pending?, retracted: Int?) {
        if let pending, handled != pending.id {
            handled = pending.id
            feel()
            shown = (pending.id, toasts.push(pending.payload["title"] ?? "", .success, ttl: .milliseconds(4000)))
            celebrations.clear()
        }
        if let retracted, let said = shown, said.id == retracted {
            toasts.dismiss(said.toast)
            shown = nil
        }
    }

    /// Another account's: nothing of the last one's is taken back under it.
    func startOver() { shown = nil }
}
