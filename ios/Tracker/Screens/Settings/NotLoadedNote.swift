// In a sheet that makes a file of the account when the account's first load
// failed with nothing on this device (docs/ios/port/
// 13-screens-social-you.md §1.4; `src/screens/settings/NotLoadedNote.jsx`):
// the words, and Try again where it can work. Offline the account loads by
// itself once the device is back.

import SwiftUI
import TrackerKit

struct NotLoadedNote: View {
    /// What the sheet would make: "the file".
    let what: String
    let again: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        let words = sync.online ? "Your trackers didn’t load, so there’s nothing to put in \(what) yet."
            : "Your trackers didn’t load. They load when you’re back online."
        VStack(alignment: .leading, spacing: Space.s2) {
            HStack(alignment: .top, spacing: Space.s2) {
                ConceptIconView(.alert, size: 18, relativeTo: .subheadline).padding(.top, 1)
                Text(verbatim: words).type(.secondary, weight: .semibold).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .combine)
            .saysOnAppear(words)
            // A second failure is said again.
            .id(again.attempt)
            if sync.online {
                Button("Try again") { again.press() }
                    .buttonStyle(.concept(.secondary, size: .sm, busy: again.isBusy(storeRetrying: store.retrying), busyLabel: "Loading"))
            }
        }
        .padding(.horizontal, 6)
    }
}

extension View {
    /// The sheet says itself that the account didn't load, so the app's toast
    /// stands aside; and once its Try again has brought the account,
    /// `landed` moves VoiceOver on.
    func saysNotLoaded(_ again: LoadRetry, landed: @escaping () -> Void) -> some View {
        modifier(NotLoadedCard(again: again, landed: landed))
    }
}

private struct NotLoadedCard: ViewModifier {
    let again: LoadRetry
    let landed: () -> Void
    @Environment(TrackerStore.self) private var store

    func body(content: Content) -> some View {
        content
            .onChange(of: [store.status != .ready, again.pressing, store.retrying], initial: true) {
                again.cardShown(store.status != .ready, storeRetrying: store.retrying)
            }
            .onChange(of: store.status == .ready) { _, isReady in
                if isReady, again.pressing || again.attempt > 0 { landed() }
            }
            .onDisappear { again.cardShown(false, storeRetrying: false) }
    }
}
