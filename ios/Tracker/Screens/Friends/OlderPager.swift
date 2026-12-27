// Show older, under a list of check-ins (docs/ios/port/
// 13-screens-social-you.md §1.4; `src/screens/friends/useOlder.js`): Friends'
// feed, a profile's Check-ins. What it loads lands above it, out of sight of
// where VoiceOver is, so it says how many came; and when the last page takes
// the button away, `onLast` moves VoiceOver to the first of them.
//
//     OlderPager(shown: cards.count, hasMore: feed.hasMore, isLoading: feed.isLoadingMore, older: older) { feed.loadMore() }
//         onLast: { focused = cards[$0].id }
//
// Keep it there with nothing older to show: it draws nothing, and still says
// what the last page brought.

import SwiftUI
import TrackerKit

struct OlderPager: View {
    let shown: Int
    let hasMore: Bool
    let isLoading: Bool
    /// `FriendsPage.older`.
    let older: FriendsPage.Older
    let load: () -> Void
    var onLast: (Int) -> Void = { _ in }
    @Environment(SyncStatus.self) private var sync
    /// How many there were when it was pressed.
    @State private var before: Int?
    @AccessibilityFocusState private var isFocused: Bool
    @State private var hadFocus = false

    var body: some View {
        VStack(spacing: Space.s2) {
            if hasMore {
                if let note = older.note {
                    QuietNote(note, icon: sync.online ? .alert : .offline).saysOnAppear(note)
                }
                Button(older.label, action: press)
                    .buttonStyle(.concept(.secondary, size: .sm, busy: isLoading, busyLabel: FriendsPage.loadingOlder, waits: older.waitsForNet))
                    .accessibilityHint(Text(verbatim: older.waitsForNet ? older.note ?? "" : ""))
                    .accessibilityFocused($isFocused)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, hasMore ? Space.s2 : 0)
        .onChange(of: isFocused) { _, focused in if focused { hadFocus = true } else if hasMore { hadFocus = false } }
        .onChange(of: [shown, isLoading ? 1 : 0]) { landed() }
    }

    private func press() {
        guard !older.waitsForNet, !isLoading else { return }
        before = shown
        load()
    }

    private func landed() {
        guard let from = before, !isLoading else { return }
        before = nil
        guard let words = FriendsPage.olderWords(shown - from) else { return }
        AccessibilityNotification.Announcement(words).post()
        if !hasMore, hadFocus { onLast(from) }
    }
}
