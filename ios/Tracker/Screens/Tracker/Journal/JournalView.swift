// A journal's entries by day (docs/ios/port/12-screens-trackers.md §8.2;
// `src/screens/tracker/journal/Journal.jsx`): a list tracker's History, on its
// page and in full. Newest first, each with its time, the word picked, its
// title, its words and its photos. Edit is the log sheet on that entry; Delete
// has Undo, except where photos go with it, which asks first. An archived
// tracker's can still be deleted.

import SwiftUI
import TrackerKit

struct JournalView: View {
    let tracker: TrackerRef
    let entries: [EntryRef]
    let now: Date
    var headingLevel = 2
    /// All of it, at …/history: its count is the heading, and more show at once.
    var full = false
    /// False on someone else's.
    var editable = true
    @TrackerPageModel private var page
    /// Pages asked for past the first.
    @State private var older = 0
    @State private var viewer: OpenPhoto?
    @State private var question: PhotoQuestion?
    @AccessibilityFocusState private var focus: JournalFocus?

    var body: some View {
        let words = TrackerPage.listWords(tracker), journal = journal(older: older)
        let count = "\(journal.total) \(journal.total == 1 ? words.one : words.many)"
        SectionBlock(title: full ? count : "Journal", headingLevel: headingLevel, meta: full || journal.total == 0 ? nil : count) {
            if journal.days.isEmpty {
                PageNote("Nothing \(words.one == "pick" ? "picked" : "written") in \(page.name(of: tracker, or: "this tracker")) yet.")
            } else {
                LazyVStack(alignment: .leading, spacing: Space.s4) {
                    ForEach(journal.days, id: \.date) { day in
                        JournalDayView(
                            tracker: tracker, day: day, headingLevel: headingLevel + 1,
                            canEdit: { editable && page.canEdit($0.entry, of: tracker) },
                            canDelete: { editable && page.canDelete($0.entry, of: tracker) },
                            focus: $focus, onEdit: { page.edit($0.entry, of: tracker) }, onDelete: delete
                        ) { item, index in
                            viewer = OpenPhoto(item: item, day: day.heading, index: index)
                        }
                    }
                }
            }
            if journal.more {
                Button("Show older \(words.many)") { showOlder(after: journal) }
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .padding(.top, Space.s3)
            }
        }
        .accessibilityFocused($focus, equals: .heading)
        .sheet(item: $question) { DeletePhotosSheet(question: $0) }
        .sheet(item: $viewer) { open in
            PhotoViewerSheet(did: Permalinks.splitAtUri(tracker.uri)?.did ?? "", photos: open.item.photos, index: open.index, when: open.when)
        }
    }

    private func journal(older: Int) -> JournalPage {
        page.journal(entries, now: now, limit: Journal.page * ((full ? 2 : 1) + older))
    }

    /// The first of the older ones takes VoiceOver: the last press may take the
    /// button away.
    private func showOlder(after shown: JournalPage) {
        older += 1
        let items = journal(older: older).days.flatMap(\.items)
        guard items.indices.contains(shown.shown) else { return }
        let id = items[shown.shown].id
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            focus = .entry(id)
        }
    }

    private func delete(_ item: JournalItem) {
        let shown = journal(older: older).days.flatMap(\.items), index = shown.firstIndex { $0.id == item.id } ?? 0
        Task {
            var isAsked = false
            let isGone = await page.delete(item.entry, of: tracker) { photos in
                isAsked = true
                return await PhotoQuestion.ask(title: item.title, photos: photos) { question = $0 }
            }
            guard isGone else { return }
            // The sheet that asked hands focus back first, to the entry that went.
            try? await Task.sleep(for: .milliseconds(isAsked ? 600 : 50))
            // The entry now in its place, else the one before it, else the heading.
            let left = shown.filter { $0.id != item.id }
            focus = left.isEmpty ? .heading : .entry(left[min(index, left.count - 1)].id)
        }
    }
}

/// Where VoiceOver goes after an entry is deleted, or older ones are shown.
enum JournalFocus: Hashable {
    case heading
    case entry(String)
}

/// The photo pressed, and the entry it is on.
private struct OpenPhoto: Identifiable {
    let item: JournalItem
    let day: String
    let index: Int

    var id: String { item.id }
    var when: String { [day, item.time].filter { !$0.isEmpty }.joined(separator: ", ") }
}

// MARK: - A day

private struct JournalDayView: View {
    let tracker: TrackerRef
    let day: JournalDay
    let headingLevel: Int
    let canEdit: (JournalItem) -> Bool
    let canDelete: (JournalItem) -> Bool
    let focus: AccessibilityFocusState<JournalFocus?>.Binding
    let onEdit: (JournalItem) -> Void
    let onDelete: (JournalItem) -> Void
    let onPhoto: (JournalItem, Int) -> Void

    var body: some View {
        // Its heading leads it; a container named for each day would crowd the
        // rotor.
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: day.heading).type(.caption, weight: .heavy, face: .display)
                .foregroundStyle(Palette.dim)
                .heading(headingLevel)
                .padding(.horizontal, 6)
            ForEach(day.items, id: \.id) { item in
                JournalEntryView(tracker: tracker, item: item, headingLevel: headingLevel + 1, actions: actions(on: item),
                                 menuLabel: "\(canEdit(item) ? "Change" : "More for") \(item.name)", focus: focus) { onPhoto(item, $0) }
                    .hairline(.bottom, item.id == day.items.last?.id ? .clear : Palette.rule)
            }
        }
    }

    private func actions(on item: JournalItem) -> [MenuItem] {
        let canEdit = canEdit(item)
        var actions: [MenuItem] = []
        if canEdit { actions.append(MenuItem(title: "Edit") { onEdit(item) }) }
        if canDelete(item) { actions.append(MenuItem(title: "Delete", role: .destructive, separated: canEdit) { onDelete(item) }) }
        return actions
    }
}

// MARK: - An entry

private struct JournalEntryView: View {
    let tracker: TrackerRef
    let item: JournalItem
    let headingLevel: Int
    let actions: [MenuItem]
    let menuLabel: String
    let focus: AccessibilityFocusState<JournalFocus?>.Binding
    let onPhoto: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            head
            if !item.title.isEmpty {
                Text(verbatim: item.title).type(.row, weight: .heavy, face: .display).foregroundStyle(Palette.ink).heading(headingLevel)
            }
            if !item.text.isEmpty { Text(verbatim: item.text).type(.body).foregroundStyle(Palette.ink2).textSelection(.enabled) }
            if !item.photos.isEmpty {
                Thumbs(did: Permalinks.splitAtUri(tracker.uri)?.did ?? "", item: item, onOpen: onPhoto).padding(.top, Space.s2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 10, leading: 6, bottom: 14, trailing: 6))
        .accessibilityElement(children: .contain)
    }

    /// The time, the word picked and what can be done, on a line 44 high that
    /// takes less of the page.
    private var head: some View {
        HStack(spacing: Space.s2) {
            let time = Text(verbatim: item.time).type(.caption, weight: .bold).foregroundStyle(Palette.dim)
            // Before the menu, and the word picked, which are both taller.
            Group {
                if actions.isEmpty { time.accessibilityFocused(focus, equals: .entry(item.id)) } else { time }
            }
            .accessibilitySortPriority(2)
            if !item.choice.isEmpty {
                Chip(item.choice, color: TrackerLabels.colorIdOf(tracker), size: .sm).accessibilitySortPriority(1)
            }
            Spacer(minLength: 0)
            if !actions.isEmpty {
                MoreMenu(label: menuLabel, items: actions)
                    .accessibilityFocused(focus, equals: .entry(item.id))
                    .padding(.trailing, -6)
            }
        }
        .frame(minHeight: Size.target)
        .padding(EdgeInsets(top: -8, leading: 0, bottom: -10, trailing: 0))
    }
}

// MARK: - Its photos

private struct Thumbs: View {
    let did: String
    let item: JournalItem
    let onOpen: (Int) -> Void

    var body: some View {
        let count = item.photos.count
        ThumbLayout {
            ForEach(Array(item.photos.enumerated()), id: \.offset) { index, photo in
                Button { onOpen(index) } label: { Thumb(did: did, photo: photo, words: Journal.photoLabel(index, count)) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim:
                        "Open \(Journal.photoLabel(index, count).lowercased()) in \(item.name): \(Journal.photoName(photo, index, count))"))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: count == 1 ? "Photo" : "\(count) photos"))
    }
}

/// A square of a photo, its words standing in until it is there.
private struct Thumb: View {
    let did: String
    let photo: EntryImage
    let words: String

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        StoredPhoto(did: did, image: photo) { phase in
            if case .shown(let picture) = phase {
                Color.clear.overlay { picture.resizable().scaledToFill().accessibilityIgnoresInvertColors() }
            } else {
                Text(verbatim: photo.alt.flatMap { JSText.trim($0).isEmpty ? nil : JSText.trim($0) } ?? words)
                    .type(.micro, weight: .semibold)
                    .foregroundStyle(Palette.dim)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.fill)
                    .innerRing(Palette.lineField, width: 1, in: shape)
            }
        }
        .clipShape(shape)
        .contentShape(shape)
    }
}

/// Squares three across, in 420 points at the most; a photo by itself takes two
/// thirds, so it reads as a photo.
nonisolated struct ThumbLayout: Layout {
    static let gap: CGFloat = 8, most: CGFloat = 420

    static func side(in width: CGFloat, count: Int) -> CGFloat {
        let width = min(width, most)
        return max(0, count == 1 ? (width - gap) * 2 / 3 : (width - 2 * gap) / 3)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = min(proposal.width ?? Self.most, Self.most)
        let side = Self.side(in: width, count: subviews.count)
        let rows = CGFloat((subviews.count + 2) / 3)
        return CGSize(width: width, height: rows * side + max(0, rows - 1) * Self.gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let side = Self.side(in: bounds.width, count: subviews.count)
        for (i, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(i % 3) * (side + Self.gap), y: bounds.minY + CGFloat(i / 3) * (side + Self.gap)),
                proposal: ProposedViewSize(width: side, height: side))
        }
    }
}
