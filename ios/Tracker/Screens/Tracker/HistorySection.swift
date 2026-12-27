// A tracker's history (docs/ios/port/12-screens-trackers.md §7.5;
// `src/screens/tracker/History.jsx`): every entry, newest first, each editable
// (the log sheet on that entry) and deletable, with Undo. It is the page's
// History (a list's is its journal), the inspector's Recent, which only reads,
// and at …/history the whole of it, fifty at a time.

import SwiftUI
import TrackerKit

/// The History of a page, or the inspector's Recent.
struct HistorySection: View {
    let tracker: TrackerRef
    let now: Date
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page
    @Environment(AppRouter.self) private var router
    @AccessibilityFocusState private var focus: HistoryFocus?

    var body: some View {
        if !compact, tracker.substrate == .list {
            JournalView(tracker: tracker, entries: page.entries(of: tracker), now: now, headingLevel: headingLevel)
        } else {
            let history = page.recent(tracker, now: now, compact: compact)
            SectionBlock(title: compact ? "Recent" : "History", headingLevel: headingLevel, action: history.hasMore ? seeAll : nil) {
                if let note = history.note { PageNote(note) }
                if history.items.isEmpty {
                    PageNote(page.nothingWords(tracker))
                } else {
                    HistoryList(tracker: tracker, items: history.items, compact: compact, focus: $focus)
                }
            }
            .accessibilityFocused($focus, equals: .heading)
        }
    }

    private var seeAll: SectionAction {
        SectionAction(label: "See all", target: .perform { router.openTrackerHistory(tracker.uri) })
    }
}

/// The history for the iPad page's rail, where a Books or Films tracker has its
/// shelf or its diary, and a project nothing.
struct TrackerHistorySection: View {
    let tracker: TrackerRef
    let now: Date

    var body: some View {
        if Library.libraryOf(tracker) != nil {
            LibraryPartsView(tracker: tracker)
        } else if tracker.substrate != .project {
            HistorySection(tracker: tracker, now: now)
        }
    }
}

/// All of it, a page at a time.
struct FullHistoryView: View {
    let tracker: TrackerRef
    let now: Date
    @TrackerPageModel private var page
    @State private var shown = TrackerPageViewModel.olderRows
    @AccessibilityFocusState private var focus: HistoryFocus?

    var body: some View {
        if tracker.substrate == .list {
            JournalView(tracker: tracker, entries: page.entries(of: tracker), now: now, full: true)
        } else {
            let history = page.history(tracker, now: now, first: shown)
            if history.items.isEmpty {
                // Not "0 entries" over it: the page's title is History.
                PageNote("Nothing logged yet.")
            } else {
                SectionBlock(title: page.countWords(tracker, history.total)) {
                    if let note = history.note { PageNote(note) }
                    HistoryList(tracker: tracker, items: history.items, focus: $focus)
                    if history.hasMore {
                        Button("Show older entries", action: showOlder)
                            .buttonStyle(.concept(.secondary, size: .sm))
                            .padding(.top, Space.s2)
                    }
                }
                .accessibilityFocused($focus, equals: .heading)
            }
        }
    }

    /// The first new row takes VoiceOver: the last page takes the button away.
    private func showOlder() {
        let from = shown
        shown += TrackerPageViewModel.olderRows
        Task {
            let items = page.history(tracker, now: now, first: shown).items
            if items.indices.contains(from) { focus = .row(items[from].id) }
        }
    }
}

/// Where VoiceOver goes after a row is deleted, or more are shown.
enum HistoryFocus: Hashable {
    case heading
    case row(HistoryItem.ID)
}

/// The rows themselves.
struct HistoryList: View {
    let tracker: TrackerRef
    let items: [HistoryItem]
    /// In the board's inspector, where the rows only read.
    var compact = false
    let focus: AccessibilityFocusState<HistoryFocus?>.Binding
    @TrackerPageModel private var page
    /// A match is corrected in its scorecard, not in the log sheet.
    @State private var match: MatchKey?
    @State private var question: PhotoQuestion?

    private struct MatchKey: Identifiable { var id: String }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if items.count > LongPage.over { LazyVStack(alignment: .leading, spacing: 0) { rows } } else { rows }
        }
        .accessibilityElement(children: .contain)
        .sheet(item: $question) { DeletePhotosSheet(question: $0) }
        .sheet(item: $match) { key in MatchSheet(tracker: tracker, rkey: key.id) { match = nil } }
    }

    private var rows: some View {
        ForEach(items) { item in
            let actions = actions(on: item)
            HistoryRow(tracker: tracker, item: item, compact: compact, actions: actions, focus: focus)
                .swipeActions(if: !actions.isEmpty, allowsFullSwipe: false) {
                    // From the edge inwards.
                    ForEach(actions.reversed()) { action in
                        Button(action.title, role: action.isDelete ? .destructive : nil, action: action.run)
                            .swipeTint(deletes: action.isDelete)
                    }
                }
                .hairline(.bottom, item.id == items.last?.id ? .clear : Palette.rule)
        }
    }

    private func actions(on item: HistoryItem) -> [HistoryAction] {
        guard !compact, page.canDelete(item.entry, of: tracker) else { return [] }
        let edit = HistoryAction(title: "Edit") {
            if tracker.substrate == .game { match = MatchKey(id: item.entry.rkey) } else { page.edit(item.entry, of: tracker) }
        }
        let delete = HistoryAction(title: "Delete", isDelete: true) { remove(item) }
        return page.canEdit(item.entry, of: tracker) ? [edit, delete] : [delete]
    }

    private func remove(_ item: HistoryItem) {
        let index = items.firstIndex { $0.id == item.id } ?? 0
        Task {
            var isAsked = false
            let isGone = await page.delete(item.entry, of: tracker) { photos in
                isAsked = true
                return await PhotoQuestion.ask(title: item.title, photos: photos) { question = $0 }
            }
            guard isGone else { return }
            // The sheet that asked hands focus back first, to the row that went.
            try? await Task.sleep(for: .milliseconds(isAsked ? 600 : 50))
            // The row now in its place, else the one before it, else the heading.
            let left = items.filter { $0.id != item.id }
            focus.wrappedValue = if left.indices.contains(index) {
                .row(left[index].id)
            } else if let last = left.last {
                .row(last.id)
            } else {
                .heading
            }
        }
    }
}

/// One thing to do with an entry: in its menu, and on a swipe.
struct HistoryAction: Identifiable {
    var title: String
    var isDelete = false
    var run: () -> Void

    var id: String { title }
}

private struct HistoryRow: View {
    let tracker: TrackerRef
    let item: HistoryItem
    let compact: Bool
    let actions: [HistoryAction]
    let focus: AccessibilityFocusState<HistoryFocus?>.Binding
    @Environment(\.dynamicTypeSize) private var textSize
    /// The day's column, "Tue 29 Sep" on one line at every size it stands at
    /// the side; the inspector's is narrower.
    @ScaledMetric(relativeTo: .footnote) private var dayWidth: CGFloat = 76
    @ScaledMetric(relativeTo: .footnote) private var compactDayWidth: CGFloat = 64

    var body: some View {
        // The day over the words at the largest text sizes.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s3))
        HStack(alignment: .top, spacing: Space.s3) {
            layout {
                // Beside photos, the day and its time are read in one go, first.
                when.modifier(ReadsFirst(isOn: !isPlain))
                what
            }
            .padding(.vertical, Self.air)
            .modifier(OneRead(isPlain: isPlain))
            .accessibilitySortPriority(isPlain ? 0 : 1)
            .modifier(RowFocus(isOn: actions.isEmpty, id: item.id, focus: focus))
            if !actions.isEmpty {
                MoreMenu(
                    label: "Change the entry from \([item.day, item.at].filter { !$0.isEmpty }.joined(separator: ", "))",
                    items: actions.map { MenuItem(title: $0.title, role: $0.isDelete ? .destructive : nil, action: $0.run) }
                )
                // 44 points on a line of 20, its dots near the row's end.
                .padding(EdgeInsets(top: Self.air - 10, leading: 0, bottom: Self.air - 10, trailing: -6))
                .modifier(RowFocus(isOn: true, id: item.id, focus: focus))
            }
        }
        // What a row with photos says comes before its menu, which starts higher.
        .modifier(ReadInOrder(isOn: !isPlain))
        .padding(.horizontal, compact ? 0 : 6)
        .contentShape(.rect)
    }

    /// No photo to stop at. A route is read with the words, "Route of the run
    /// yesterday, 6.1 km": it is only looked at.
    private var isPlain: Bool { item.images.isEmpty }

    /// Over and under a row's words, and part of what VoiceOver frames: the
    /// row is swiped, so its words are 44 points tall there too.
    private static let air: CGFloat = 12

    private var when: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: item.day).type(.caption, weight: .bold).foregroundStyle(Palette.dim)
            if !item.time.isEmpty { Text(verbatim: item.time).type(.caption, weight: .semibold).foregroundStyle(Palette.faint) }
        }
        .padding(.top, 1)
        .frame(width: textSize.isAccessibilitySize ? nil : compact ? compactDayWidth : dayWidth, alignment: .leading)
    }

    private var what: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !item.title.isEmpty { Text(verbatim: item.title).type(.rowSm, weight: .heavy) }
            if !item.reading.isEmpty {
                // A workout's line breaks only between its parts.
                Text(verbatim: Workout.isWorkout(tracker) ? LineBreaks.keepParts(item.reading) : item.reading).type(.rowSm, weight: .heavy)
            }
            if !compact, let route = item.route {
                RouteFigureView(polyline: route.polyline, tracker: tracker, label: route.label, size: .sm)
                    .padding(EdgeInsets(top: 4, leading: 0, bottom: 2, trailing: 0))
            }
            if !item.text.isEmpty { Text(verbatim: words).type(.body).foregroundStyle(Palette.ink2) }
            if !item.flag.rawValue.isEmpty {
                Text(verbatim: item.flag.rawValue).type(.micro).foregroundStyle(Palette.dim)
            }
            if !compact { EntryImagesView(did: Permalinks.splitAtUri(tracker.uri)?.did ?? "", images: item.images) }
        }
        .foregroundStyle(Palette.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The note, cut in the inspector.
    private var words: String { compact ? TrackerPageViewModel.cut(item.text) : item.text }
}

/// Read in one go, unless there are photos in it to stop at.
private struct OneRead: ViewModifier {
    let isPlain: Bool

    func body(content: Content) -> some View {
        if isPlain {
            // The whole of it: combined words are framed as tight as they are drawn.
            content.accessibilityElement(children: .combine).contentShape(.accessibility, .rect)
        } else {
            content.accessibilityElement(children: .contain)
        }
    }
}

private struct ReadsFirst: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.accessibilityElement(children: .combine).accessibilitySortPriority(1) } else { content }
    }
}

private struct RowFocus: ViewModifier {
    let isOn: Bool
    let id: HistoryItem.ID
    let focus: AccessibilityFocusState<HistoryFocus?>.Binding

    func body(content: Content) -> some View {
        if isOn { content.accessibilityFocused(focus, equals: .row(id)) } else { content }
    }
}
