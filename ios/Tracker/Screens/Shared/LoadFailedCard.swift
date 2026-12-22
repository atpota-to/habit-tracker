// A screen's own card for a first load that failed (docs/ios/port/
// 11-screens-home-checkin.md §2.16; `hooks/useLoadRetry.js` with an `Empty`):
// "Your trackers didn't load", and Try again. Home, the check-in, its summary
// and the check-ins say it here, and the app's toast stands aside.
//
// Offline there is no Try again, which could only fail: the account loads by
// itself when the device is back online.

import SwiftUI
import TrackerKit

struct LoadFailedCard: View {
    let title: String
    /// Online, over Try again.
    var message = "Check the connection and try again."
    /// "They load when you’re back online."
    let offlineMessage: String
    /// Try again's.
    var size: ButtonSize = .lg
    /// The screen's, which outlives the card.
    let retry: LoadRetry
    /// Takes the focus Try again had, once the account loads: the page's title
    /// unless said.
    var onLoaded: (() -> Void)?
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        // A read that fails again puts up a new card, which is announced again.
        Card(title: title, message: message, offlineMessage: offlineMessage, size: size, retry: retry).id(retry.attempt)
            .saysLoadError(true)
            .onDisappear {
                // What was pressed went with the card: on to the page it left.
                guard store.status != .error, retry.takeFocus() else { return }
                if let onLoaded { onLoaded() } else { router.focus.focusTitle() }
            }
    }

    private struct Card: View {
        let title: String
        let message: String
        let offlineMessage: String
        let size: ButtonSize
        let retry: LoadRetry
        @Environment(TrackerStore.self) private var store
        @Environment(SyncStatus.self) private var sync
        @AccessibilityFocusState private var isFocused: Bool

        var body: some View {
            if sync.online {
                EmptyState(title: title, message: message, icon: .alert, live: true) {
                    Button("Try again") { retry.press() }
                        .buttonStyle(.concept(
                            .secondary, size: size, busy: retry.isBusy(storeRetrying: store.retrying), busyLabel: "Loading"))
                        .accessibilityFocused($isFocused)
                }
                .onAppear { if retry.takeFocus() { isFocused = true } }
            } else {
                EmptyState(title: title, message: offlineMessage, icon: .alert, live: true)
            }
        }
    }
}
