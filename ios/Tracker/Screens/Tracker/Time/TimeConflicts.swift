// A timer stopped on two devices (docs/ios/port/12-screens-trackers.md §8.1;
// `src/screens/tracker/time/ReconcileCard.jsx`): the same clock was stopped
// twice, so two sessions share its start. A card for each says so, offers each
// stop, and Keep this stop deletes the others.
//
// "A timer was stopped on two devices · Resolve" opens this page with its
// first card's heading focused. On iPad the cards stand over the foot.

import SwiftUI
import TrackerKit

struct TimeConflicts: View {
    let tracker: TrackerRef
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page
    @AccessibilityFocusState private var focus: String?

    var body: some View {
        let conflicts = page.conflicts(of: tracker)
        if !conflicts.isEmpty {
            VStack(alignment: .leading, spacing: Space.s6) {
                ForEach(conflicts, id: \.id) { conflict in
                    ReconcileCard(tracker: tracker, conflict: conflict, headingLevel: headingLevel, compact: compact) { settled(conflict) }
                        .accessibilityFocused($focus, equals: conflict.id)
                }
            }
            .task { await arrive(conflicts) }
        }
    }

    /// The toast's Resolve brought you here for this.
    private func arrive(_ conflicts: [ConflictChoice]) async {
        guard page.router.hints.takeReconcile(tracker.uri) else { return }
        // Once the push is over: its own first focus is the page's.
        try? await Task.sleep(for: .milliseconds(600))
        if !Task.isCancelled { focus = conflicts.first?.id }
    }

    /// The card goes with its conflict: on to the next, or back to the page.
    private func settled(_ conflict: ConflictChoice) {
        if let next = page.conflicts(of: tracker).first(where: { $0.id != conflict.id }) {
            focus = next.id
        } else {
            page.router.focus.focusTitle()
        }
    }
}

private struct ReconcileCard: View {
    let tracker: TrackerRef
    let conflict: ConflictChoice
    let headingLevel: Int
    let compact: Bool
    let onKept: () -> Void
    @TrackerPageModel private var page
    @State private var pick = ""

    var body: some View {
        // A stop whose session has gone since is no pick.
        let chosen = conflict.options.first { $0.value == pick }
        ConceptCard(title: "Stopped on two devices", headingLevel: headingLevel, pad: compact ? .md : .lg) {
            VStack(alignment: .leading, spacing: Space.s3) {
                Text(verbatim: conflict.text).type(.body, weight: .medium)
                    .foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                ChoiceGroup(legend: "Which stop is right for the \(conflict.startText) session?", hideLegend: true, selection: $pick) {
                    ForEach(conflict.options, id: \.value) { ChoiceCard(value: $0.value, title: $0.title, description: $0.description) }
                }
                Button("Keep this stop") {
                    guard let chosen else { return }
                    if page.keep(chosen, of: conflict, on: tracker) { onKept() } else { pick = "" }
                }
                .buttonStyle(.concept(.secondary, size: compact ? .sm : .md))
                .disabled(chosen == nil)
            }
        }
    }
}
