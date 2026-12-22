// One of your own records the store doesn't hold yet, said plainly
// (docs/ios/port/12-screens-trackers.md §1.5;
// `src/screens/shared/MissingRecord.jsx`): a tracker's page, its settings, a
// board and an area each use it with their own words, and someone else's
// tracker for its own read's answer. `MissingRecord` has the reasons and the
// words; `TryAgainButton` is the way back from a load that failed, here and in
// `LoadNoticeView`.

import SwiftUI
import TrackerKit

struct MissingRecordView<Action: View>: View {
    private let why: MissingRecord.Why
    private let title: String
    private let message: String?
    private let onRetry: (() -> Void)?
    private let busy: Bool
    private let live: Bool
    private let action: Action

    /// - Parameters:
    ///   - message: `MissingRecord.failedLine` for a failed read that has none.
    ///   - onRetry: What Try again does, busy while `busy`; the whole store
    ///     loads again without it.
    ///   - live: Said when it comes up: always, but for one that is gone,
    ///     which the page says of its own when it follows a loading state.
    ///   - action: A way on: to your trackers, New tracker. After Try again.
    init(
        why: MissingRecord.Why, title: String, message: String? = nil, onRetry: (() -> Void)? = nil, busy: Bool = false,
        live: Bool? = nil, @ViewBuilder action: () -> Action = { EmptyView() }
    ) {
        self.why = why
        self.title = title
        self.message = message ?? (why == .failed ? MissingRecord.failedLine : nil)
        self.onRetry = onRetry
        self.busy = busy
        self.live = live ?? (why != .gone)
        self.action = action()
    }

    /// The card TrackerKit worked out.
    init(
        _ record: MissingRecord, onRetry: (() -> Void)? = nil, busy: Bool = false,
        @ViewBuilder action: () -> Action = { EmptyView() }
    ) {
        self.init(why: record.why, title: record.title, message: record.line, onRetry: onRetry, busy: busy,
                  live: record.announced, action: action)
    }

    var body: some View {
        if why == .failed {
            EmptyState(title: title, message: message, icon: icon, live: live) {
                TryAgainButton(size: .sm, onRetry: onRetry, busy: busy)
                action
            }
        } else {
            EmptyState(title: title, message: message, icon: icon, live: live) { action }
        }
    }

    private var icon: ConceptIcon? {
        switch why {
        case .failed, .refused: .alert
        case .offline: .offline
        case .gone: nil
        }
    }
}

/// Try again, after a load that failed. Without `onRetry` the whole store loads
/// again, and it is busy until that answers, or while the store is loading
/// again by itself; with it, while `busy`.
struct TryAgainButton: View {
    private let size: ButtonSize
    private let variant: ButtonVariant
    private let onRetry: (() -> Void)?
    private let busy: Bool
    private let busyLabel: String
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var isLoading = false
    @State private var wasPressed = false
    /// VoiceOver is on it, or was as it went.
    @State private var hasFocus = false
    @State private var isShown = false
    @AccessibilityFocusState private var isFocused: Bool

    init(size: ButtonSize = .lg, variant: ButtonVariant = .secondary, onRetry: (() -> Void)? = nil, busy: Bool = false,
         busyLabel: String = MissingRecord.tryingAgain) {
        self.size = size
        self.variant = variant
        self.onRetry = onRetry
        self.busy = busy
        self.busyLabel = busyLabel
    }

    var body: some View {
        let isBusy = onRetry == nil ? isLoading || store.retrying : busy
        Button(MissingRecord.tryAgain, action: press)
            .buttonStyle(.concept(variant, size: size, busy: isBusy, busyLabel: busyLabel))
            .accessibilityFocused($isFocused)
            .onAppear { isShown = true }
            // What the retry brought took its place while VoiceOver was on it.
            .onDisappear {
                isShown = false
                if wasPressed, hasFocus { router.focus.focusTitle() }
            }
            .onChange(of: isFocused) { _, focused in
                if focused { return hasFocus = true }
                // It loses focus by going, too, which isn't VoiceOver moving on.
                Task {
                    try? await Task.sleep(for: .milliseconds(50))
                    if isShown, !isFocused { hasFocus = false }
                }
            }
    }

    private func press() {
        wasPressed = true
        if let onRetry { return onRetry() }
        isLoading = true
        Task {
            await store.refresh()
            isLoading = false
        }
    }
}

extension View {
    /// While a "wasn’t saved" card is up for `uri`: the dropped-write toast
    /// leaves that tracker out, and the toast that said it was made goes.
    func refusedCard(uri: String?, active: Bool) -> some View { modifier(RefusedCard(uri: uri, active: active)) }
}

private struct RefusedCard: ViewModifier {
    let uri: String?
    let active: Bool
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .onChange(of: active ? store.refused : nil, initial: true) {
                if active { store.claimRefused(uri) }
            }
            .onChange(of: active ? uri : nil, initial: true) { _, uri in
                if let uri, let made = router.hints.takeMadeToast(uri), toasts.isShowing(made) { toasts.dismiss(made) }
            }
    }
}
