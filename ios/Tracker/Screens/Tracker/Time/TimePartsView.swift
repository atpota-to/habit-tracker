// A timer's week by category and today's sessions (docs/ios/port/
// 12-screens-trackers.md §8.1; `src/screens/tracker/time/TimeParts.jsx`): the
// session running counts as it runs, and each logged one can be changed in the
// log sheet or deleted, with Undo. A week whose categories are tiles already
// still shows whole: it is a split, not a figure.

import SwiftUI
import TrackerKit

struct TimePartsView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let now: Date
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page

    var body: some View {
        // Nothing at all without a week, or the page keeps a gap for it.
        let running = page.store.runningTimer
        if running?.trackerUri == tracker.uri || !week(ClockReading(running: running, liveSeconds: 0)).isEmpty {
            ClockReader(of: tracker.uri) { reading in
                let week = week(reading)
                if !week.isEmpty {
                    SectionBlock(title: "This week by category", headingLevel: headingLevel) {
                        HBar(segments: week, layout: .rows, tone: .surface).padding(.horizontal, compact ? 0 : 6)
                    }
                }
            }
        }
        if !compact { TodaySessions(tracker: tracker, rows: page.todaySessions(entries, now: now), headingLevel: headingLevel) }
    }

    private func week(_ reading: ClockReading) -> [HBarSegment] { page.weekByCategory(tracker, entries, clock: reading) }
}

private struct TodaySessions: View {
    let tracker: TrackerRef
    let rows: [SessionRow]
    let headingLevel: Int
    @TrackerPageModel private var page
    @AccessibilityFocusState private var focus: Focus?

    private enum Focus: Hashable { case heading, row(String) }

    var body: some View {
        let total = rows.reduce(0) { $0 + $1.seconds }
        SectionBlock(title: "Today", headingLevel: headingLevel, meta: rows.isEmpty ? nil : DurationText.formatDurationPadded(total)) {
            if rows.isEmpty {
                PageNote("No sessions yet today.")
            } else {
                ConceptList(label: "Today's sessions") {
                    ForEach(rows, id: \.id) { row in
                        ListRow(title: row.title, subtitle: row.subtitle, value: ListRowValue(row.value), size: .sm, trailing: {
                            // One only shown here from Apple Health is changed
                            // there.
                            if !page.isArchived(tracker), page.canDelete(row.entry, of: tracker) {
                                let canEdit = page.canEdit(row.entry, of: tracker)
                                MoreMenu(
                                    label: "\(canEdit ? "Change" : "More for") \(row.label)",
                                    items: (canEdit ? [MenuItem(title: "Edit") { page.edit(row.entry, of: tracker) }] : [])
                                        + [MenuItem(title: "Delete", role: .destructive) { delete(row) }])
                                .accessibilityFocused($focus, equals: .row(row.id))
                            }
                        })
                    }
                }
            }
        }
        .accessibilityFocused($focus, equals: .heading)
    }

    private func delete(_ row: SessionRow) {
        let index = rows.firstIndex { $0.id == row.id } ?? 0
        Task {
            // A session has no photos to ask about.
            guard await page.delete(row.entry, of: tracker, confirm: { _ in true }) else { return }
            try? await Task.sleep(for: .milliseconds(50))
            // The session now in its place, else the one before it, else the heading.
            let left = rows.filter { $0.id != row.id }
            focus = left.isEmpty ? .heading : .row(left[min(index, left.count - 1)].id)
        }
    }
}
