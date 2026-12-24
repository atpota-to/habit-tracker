// A Books or Films tracker's From another app, in its settings (docs/ios/port/
// 14-books-and-films.md §6.5; `src/screens/library/LibrarySection.jsx`): where
// its books or films are kept and what counts, fixed when it was made, and the
// ones from before it, while they aren't counted yet.

import SwiftUI
import TrackerKit

struct LibrarySectionView: View {
    let tracker: TrackerRef
    var bare = false
    @State private var isCounting = false
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        if let library = Library.libraryOf(tracker) {
            let info = Library.info(library)
            SettingsSection(.connection, bare: bare) {
                VStack(spacing: 0) {
                    ReadRow(title: "Kept in", value: info.app)
                    ReadRow(title: "Counts", value: library == .books ? "Books you finish" : "Films you watch", isLast: true)
                }
                if (tracker.tracker.connection?.backfilledAt ?? "").isEmpty {
                    Button(info.words.importLabel, action: count)
                        .buttonStyle(.concept(.secondary, size: .sm, busy: isCounting, busyLabel: "Counting"))
                        .disabled(!sync.online)
                    if !sync.online { FormNote("You’re offline. This needs a connection.") }
                }
            }
        }
    }

    private func count() {
        isCounting = true
        Task {
            await store.backfillWithFeedback(tracker)
            isCounting = false
        }
    }
}
