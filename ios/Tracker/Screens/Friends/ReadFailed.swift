// A read that didn't come back, said where its content would be (docs/ios/port/
// 13-screens-social-you.md §1.4; `src/screens/friends/ReadFailed.jsx`): the
// words, in ink and never red, then Try again. Offline Try again could only
// fail, so it isn't offered, and `offline` says what waits for the connection.
//
//     ReadFailed("Couldn’t load the replies.", offline: "The replies load when you’re back online.",
//                busy: thread.isRetrying) { thread.retry() }

import SwiftUI
import TrackerKit

struct ReadFailed: View {
    private let words: String
    private let offline: String?
    private let isCentered: Bool
    private let busy: Bool
    private let onRetry: (() -> Void)?
    @Environment(SyncStatus.self) private var sync

    /// - Parameters:
    ///   - offline: In place of `words` with no connection.
    ///   - busy: Its read is running again.
    init(_ words: String, offline: String? = nil, centered: Bool = false, busy: Bool = false, onRetry: (() -> Void)? = nil) {
        self.words = words
        self.offline = offline
        isCentered = centered
        self.busy = busy
        self.onRetry = onRetry
    }

    var body: some View {
        let said = sync.online ? words : offline ?? words
        FlowLayout(spacing: Space.s2, lineSpacing: 0, lines: isCentered ? .center : .leading) {
            // Read before the button, which starts higher.
            QuietNote(said, icon: !sync.online && offline != nil ? .offline : .alert).accessibilitySortPriority(1)
            if sync.online, let onRetry { TryAgainButton(size: .sm, variant: .text, onRetry: onRetry, busy: busy) }
        }
        .accessibilityElement(children: .contain)
        .saysOnAppear(said)
    }
}

/// A small icon and a line in ink: a read that failed, what waits for the
/// connection.
struct QuietNote: View {
    private let words: String
    private let icon: ConceptIcon

    init(_ words: String, icon: ConceptIcon) {
        self.words = words
        self.icon = icon
    }

    var body: some View {
        HStack(alignment: .top, spacing: Space.s1) {
            // On the words' first line.
            ConceptIconView(icon, size: 16, relativeTo: .caption).padding(.top, 1)
            Text(verbatim: words).type(.caption, weight: .semibold).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("ReadFailed") {
    VStack(alignment: .leading, spacing: Space.s5) {
        ReadFailed("Couldn’t load the replies.") {}
        ReadFailed("Couldn’t load other people’s check-ins.", offline: "You’re offline. These are from earlier.", busy: true) {}
    }
    .padding()
    .appEnvironment(.preview())
}
#endif
