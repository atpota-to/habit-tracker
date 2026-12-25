// A toast that stands for a state (docs/ios/port/11-screens-home-checkin.md
// §2.10; `src/app/effects/useStateToast.js`): while the state holds, exactly
// one, with no close button. New words replace it, it goes when the state
// does, and one whose action ran comes back if the state still holds.
//
//     view.stateToast(show, SignInPrompt.toast(reason: reason, online: online)) { signIn() }
//
// The rule is TrackerKit's `StateToastRule`; this keeps the toast it speaks of.

import SwiftUI
import TrackerKit

extension View {
    /// Keeps `toast` up while `show` holds. `perform` is its action's.
    func stateToast(_ show: Bool, _ toast: StateToast, perform: @escaping () -> Void) -> some View {
        modifier(StateToastEffect(show: show, toast: toast, perform: perform))
    }
}

/// The one toast of a state, and whether it is up.
@MainActor final class StateToastKeeper {
    private let toasts: ToastCenter
    private var rule = StateToastRule()
    private var id: Int?
    /// The latest of each drawing's, so the toast never runs an old one.
    var perform: () -> Void = {}

    init(toasts: ToastCenter) { self.toasts = toasts }

    /// Still on screen, fading out or not: one on its way out is gone once it
    /// has gone, so what comes back never overlaps it.
    var isUp: Bool { toasts.toasts.contains { $0.id == id } }
    /// The one it held has gone, its action run. Putting one up changes nothing
    /// here: SwiftUI drops a change that comes twice in a frame, and the toast
    /// whose state had just ended stayed for good.
    var isGone: Bool {
        let up = isUp
        return id != nil && !up
    }

    func update(show: Bool, toast: StateToast) {
        switch rule.step(show: show, message: toast.message, isUp: isUp) {
        case .keep: break
        case .push: push(toast)
        case .replace:
            dismiss()
            push(toast)
        case .dismiss: dismiss()
        }
    }

    /// What showed the state has gone.
    func end() {
        dismiss()
        rule = StateToastRule()
    }

    private func push(_ toast: StateToast) {
        id = toasts.push(toast.message, toast.isError ? .error : .info, ttl: nil,
                         action: toast.action.map { ToastAction(label: $0) { [weak self] in self?.perform() } },
                         dismissible: false)
    }

    private func dismiss() {
        if let id { toasts.dismiss(id) }
        id = nil
    }
}

private struct StateToastEffect: ViewModifier {
    let show: Bool
    let toast: StateToast
    let perform: () -> Void
    @Environment(ToastCenter.self) private var toasts
    @State private var keeper: StateToastKeeper?

    private struct Holding: Equatable {
        var show: Bool
        var toast: StateToast
    }

    func body(content: Content) -> some View {
        keeper?.perform = perform
        return content
            .onChange(of: Holding(show: show, toast: toast), initial: true) { _, now in update(now) }
            .onChange(of: keeper?.isGone ?? false) { _, isGone in
                if isGone { update(Holding(show: show, toast: toast)) }
            }
            .onDisappear { keeper?.end() }
    }

    private func update(_ now: Holding) {
        let keeper = keeper ?? StateToastKeeper(toasts: toasts)
        self.keeper = keeper
        keeper.perform = perform
        keeper.update(show: now.show, toast: now.toast)
    }
}
