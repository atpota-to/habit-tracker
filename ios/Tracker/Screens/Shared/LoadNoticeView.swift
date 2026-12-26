// A load that failed over what it didn't stop, in one line
// (docs/ios/port/12-screens-trackers.md §1.5;
// `src/screens/shared/LoadNotice.jsx`): Trackers and its board over the list, a
// tracker's page and its settings over the figures this device kept. When there
// is something to say is `LoadNotice.make`.

import SwiftUI
import TrackerKit

struct LoadNoticeView: View {
    private let notice: LoadNotice?
    private let onRetry: (() -> Void)?
    private let busy: Bool

    /// With no notice it isn't there at all, so a column leaves no gap for it;
    /// one that arrives is said aloud.
    ///
    /// - Parameter onRetry: What Try again does, busy while `busy`; the whole
    ///   store loads again without it.
    init(notice: LoadNotice?, onRetry: (() -> Void)? = nil, busy: Bool = false) {
        self.notice = notice
        self.onRetry = onRetry
        self.busy = busy
    }

    var body: some View {
        if let notice {
            HStack(alignment: .top, spacing: Space.s2) {
                // On the words' first line.
                ConceptIconView(notice.offline ? .offline : .alert, size: 18, relativeTo: .subheadline).padding(.top, 1)
                FlowLayout(spacing: Space.s4, lineSpacing: Space.s2) {
                    Text(verbatim: notice.text).type(.secondary, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                    if notice.retry { TryAgainOnALine(onRetry: onRetry, busy: busy) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Palette.ink)
            .onChange(of: notice.text, initial: true) { _, words in AccessibilityNotification.Announcement(words).post() }
        }
    }
}

/// Try again takes a line of the words' height, so the line sits the same with
/// it or without it: its 44 points reach over the line's edges.
private struct TryAgainOnALine: View {
    let onRetry: (() -> Void)?
    let busy: Bool
    @ScaledMetric(relativeTo: .subheadline) private var line = TypeRole.secondary.spec.line

    var body: some View {
        TryAgainButton(size: .sm, variant: .text, onRetry: onRetry, busy: busy)
            .fixedSize()
            .frame(height: line)
            .padding(.leading, -Space.s2)
    }
}
