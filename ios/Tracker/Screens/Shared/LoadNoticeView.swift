// A load that failed over what it didn't stop, in one line
// (docs/ios/port/12-screens-trackers.md §1.5;
// `src/screens/shared/LoadNotice.jsx`): Trackers and its board over the list, a
// tracker's page and its settings over the figures this device kept. When there
// is something to say is `LoadNotice.make`.

import SwiftUI
import TrackerKit

struct LoadNoticeView: View {
    private let notice: LoadNotice?

    /// Keep it in the page with no notice too: it takes no room, and a notice
    /// that arrives is said aloud.
    init(notice: LoadNotice?) { self.notice = notice }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let notice {
                HStack(alignment: .top, spacing: Space.s2) {
                    // On the words' first line.
                    ConceptIconView(notice.offline ? .offline : .alert, size: 18, relativeTo: .subheadline)
                        .padding(.top, 1)
                    FlowLayout(spacing: Space.s4, lineSpacing: Space.s2) {
                        Text(verbatim: notice.text).type(.secondary, weight: .semibold)
                            .fixedSize(horizontal: false, vertical: true)
                        if notice.retry { TryAgainOnALine() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Palette.ink)
            }
        }
        .onChange(of: notice?.text, initial: true) { _, words in
            if let words { AccessibilityNotification.Announcement(words).post() }
        }
    }
}

/// Try again takes a line of the words' height, so the line sits the same with
/// it or without it: its 44 points reach over the line's edges.
private struct TryAgainOnALine: View {
    @ScaledMetric(relativeTo: .subheadline) private var line = TypeRole.secondary.spec.line

    var body: some View {
        TryAgainButton(size: .sm, variant: .text)
            .fixedSize()
            .frame(height: line)
            .padding(.leading, -Space.s2)
    }
}
