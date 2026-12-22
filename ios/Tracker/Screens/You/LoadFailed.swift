// In place of the level card when the account's first load failed with nothing
// on this device (docs/ios/port/13-screens-social-you.md §1.4;
// `src/screens/you/LoadFailed.jsx`): shapes that will never fill say so
// instead. You and Achievements.
//
// Offline there is no Try again, which could only fail: the account loads by
// itself once the device is back online.

import SwiftUI
import TrackerKit

struct LoadFailedView: View {
    /// The screen's, which outlives the card.
    let again: LoadRetry

    var body: some View {
        // One that fails again is a new card, and is announced again.
        Card(again: again).id(again.attempt)
    }

    private struct Card: View {
        let again: LoadRetry
        @Environment(TrackerStore.self) private var store
        @Environment(SyncStatus.self) private var sync

        var body: some View {
            if sync.online {
                EmptyState(
                    title: "Your trackers didn’t load",
                    message: "Your level and badges come from them. Check the connection and try again.", icon: .alert, live: true
                ) {
                    Button("Try again") { again.press() }
                        .buttonStyle(.concept(.secondary, busy: again.isBusy(storeRetrying: store.retrying), busyLabel: "Loading"))
                }
            } else {
                EmptyState(
                    title: "Your trackers didn’t load",
                    message: "Your level and badges show once they load, when you’re back online.", icon: .alert, live: true)
            }
        }
    }
}
