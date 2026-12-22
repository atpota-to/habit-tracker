// Trackers as a list (docs/ios/port/12-screens-trackers.md §2, §3.1; artboard
// D4; `Trackers.jsx`): every tracker by the check-in that asks for it or by
// area, each with its one-tap action. What folds, what is counted and which
// card stands in for a list that isn't there are `TrackersList`'s.

import SwiftUI
import TrackerKit

struct TrackersListView: View {
    let now: Date
    @Binding var arriving: String?
    let scroller: ScrollViewProxy
    @TrackersModel private var model
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The finished check-ins opened, by group.
    @State private var opened: Set<String> = []
    /// Archived, once it was opened or closed by hand; nil is as it starts.
    @State private var showsArchived: Bool?
    @State private var grouped = KeptGroups()
    @State private var kept = KeptWords<TrackersViewModel.RowWords>()
    @State private var isMakingArea = false
    @FocusState private var focusedArea: String?
    @AccessibilityFocusState private var heardArea: String?

    /// The list's widest line on iPad.
    static let measure: CGFloat = 760

    var body: some View {
        let list = model.list(now: now, in: grouped)
        VStack(alignment: .leading, spacing: 0) {
            LoadNoticeView(notice: list.notice).padding(list.notice == nil ? EdgeInsets() : Self.noticeInsets)
            if let state = list.state {
                ListStateView(state).padding(.top, Space.s4)
            } else {
                if list.allArchived == nil { tools(list) }
                if let noMatch = list.noMatch {
                    ListStateView(noMatch).padding(.top, Space.s4)
                } else {
                    groups(list)
                }
            }
        }
        .frame(maxWidth: layout == .desktop ? Self.measure : nil, alignment: .leading)
        .sheet(isPresented: $isMakingArea) { NewAreaSheet() }
        .onAppear(perform: openArchivedOnce)
        .onChange(of: list.isSearching) { showsArchived = nil }
        .onChange(of: arriving.map { list.arrival(at: $0, status: store.status) }, initial: true) { _, step in arrive(step) }
    }

    private var isByArea: Bool { router.trackersView.grouping == .folder }

    /// The load line's icon stands in line with the rows' text.
    static let noticeInsets = EdgeInsets(top: 20, leading: 6, bottom: 16, trailing: -4)

    // MARK: The tools

    private func tools(_ list: TrackersList) -> some View {
        // The tools go under a count they don't fit beside, at a large text size.
        FlowLayout(spacing: Space.s2, lines: .spread) {
            TrackersCount(words: list.count, isSearching: list.isSearching)
            FlowLayout(spacing: Space.s2) {
                if isByArea, layout == .desktop { newArea }
                GroupSelect()
            }
        }
        .frame(minHeight: Size.target)
        .padding(layout == .phone ? EdgeInsets(top: 6, leading: 6, bottom: 0, trailing: -4)
            : EdgeInsets(top: 0, leading: 0, bottom: Space.s2, trailing: 0))
    }

    private var newArea: some View {
        Button(AreaWords.newArea) { isMakingArea = true }.buttonStyle(.concept(.text, size: .sm, icon: .plus))
    }

    // MARK: The groups

    private func groups(_ list: TrackersList) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if let words = list.allArchived {
                EmptyState(title: words.title, message: AllArchivedWords.list).padding(.top, Space.s4).padding(.bottom, 10)
            }
            ForEach(list.folded, id: \.key) { group in
                ConceptDisclosure(title: group.title ?? "", meta: group.meta, icon: .check, isExpanded: isOpen(group.key)) {
                    VStack(spacing: 0) { rows(group.trackers) }
                }
                .padding(.top, 2)
                .padding(.bottom, 10)
            }
            ForEach(list.sections, id: \.key) { group in
                section(group, isFirst: group.key == list.sections.first?.key)
            }
            // On iPad it is among the tools.
            if isByArea, layout == .phone, !list.isSearching, list.allArchived == nil { newArea.padding(.top, 10 + Space.s3) }
            if !list.archived.isEmpty {
                ConceptDisclosure(title: TrackersList.archivedTitle, meta: list.archivedMeta, isExpanded: archivedBinding(list)) {
                    VStack(spacing: 0) { rows(list.archived) }
                }
                .padding(.top, (list.sections.isEmpty ? 0 : 10) + Space.s6)
            }
        }
        // A list with no heading of its own still has a name.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: TrackersList.untitled), isEnabled: list.sections.contains { $0.title == nil })
        .modifier(ListCard(isDrawn: layout == .desktop))
    }

    @ViewBuilder private func section(_ group: BoardGroup, isFirst: Bool) -> some View {
        if let title = group.title {
            GroupHead(title: title, meta: group.meta, folder: group.kind == .folder ? group.key : nil, focused: $focusedArea, heard: $heardArea)
                .padding(.top, isFirst ? 0 : 10)
                .id(group.key)
        }
        if group.trackers.isEmpty {
            Text(verbatim: group.empty ?? TrackersList.nothingYet).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                .padding(EdgeInsets(top: 6, leading: 6, bottom: 10, trailing: 6))
        } else {
            rows(group.trackers)
        }
    }

    private func rows(_ trackers: [TrackerRef]) -> some View {
        ForEach(TrackerListItem.items(trackers)) { TrackerListRow(tracker: $0.tracker, now: now, isLast: $0.isLast, kept: kept) }
    }

    private func isOpen(_ key: String) -> Binding<Bool> {
        Binding(get: { opened.contains(key) }, set: { if $0 { opened.insert(key) } else { opened.remove(key) } })
    }

    // MARK: Archived

    private func archivedBinding(_ list: TrackersList) -> Binding<Bool> {
        Binding(get: { showsArchived ?? list.opensArchived }, set: { showsArchived = $0 })
    }

    /// The board's "See them in the list" opens it for this visit.
    private func openArchivedOnce() {
        guard router.trackersView.archivedOpen else { return }
        showsArchived = true
        router.trackersView.archivedOpen = false
    }

    // MARK: Coming from an area (§2.8)

    private func arrive(_ step: TrackersList.Arrival?) {
        switch step {
        case nil, .wait?: break
        case .letGo?: arriving = nil
        case .show(let key)?:
            arriving = nil
            Task {
                // Once the heading is in the page.
                try? await Task.sleep(for: .milliseconds(50))
                withAnimation(Motion.step.unless(reduceMotion)) { scroller.scrollTo(key, anchor: .center) }
                focusedArea = key
                heardArea = key
            }
        }
    }
}

/// One row's tracker and its place. A check-in may list a tracker twice, which
/// draws it twice.
struct TrackerListItem: Identifiable {
    let id: String
    let tracker: TrackerRef
    let isLast: Bool

    static func items(_ trackers: [TrackerRef]) -> [TrackerListItem] {
        var seen: [String: Int] = [:]
        return trackers.enumerated().map { i, t in
            let n = seen[t.uri, default: 0]
            seen[t.uri] = n + 1
            return TrackerListItem(id: n == 0 ? t.uri : "\(t.uri)#\(n)", tracker: t, isLast: i == trackers.count - 1)
        }
    }
}

/// "10 trackers", said again when a search changes it.
private struct TrackersCount: View {
    let words: String
    let isSearching: Bool

    var body: some View {
        Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
            .task(id: words) {
                // Once the typing pauses.
                guard isSearching, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
                AccessibilityNotification.Announcement(words).post()
            }
    }
}

/// A group's heading. An area's words open its page: one stop, as tall as a
/// target.
private struct GroupHead: View {
    let title: String
    let meta: String
    /// The area's folder; nil for a check-in and "In no area".
    let folder: String?
    let focused: FocusState<String?>.Binding
    let heard: AccessibilityFocusState<String?>.Binding
    @Environment(AppRouter.self) private var router
    @State private var isHovered = false

    var body: some View {
        // The meta goes under a title it doesn't fit beside.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                name.fixedSize()
                Spacer(minLength: 0)
                detail.fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                detail
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(EdgeInsets(top: 6, leading: 6, bottom: 2, trailing: 6))
    }

    @ViewBuilder private var name: some View {
        if let folder {
            Button { router.openArea(uri: folder) } label: {
                words.contentShape(.rect.inset(by: -10))
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .focused(focused, equals: folder)
            .accessibilityFocused(heard, equals: folder)
            .accessibilityAddTraits(.isLink)
            .accessibilityRemoveTraits(.isButton)
            .heading(2)
            .opens(.area(uri: folder))
        } else {
            words.heading(2)
        }
    }

    private var words: some View {
        Text(verbatim: title).underline(isHovered).type(.buttonSm, line: 24).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
    }

    @ViewBuilder private var detail: some View {
        if !meta.isEmpty { Text(verbatim: meta).type(.caption, weight: .semibold).foregroundStyle(Palette.dim) }
    }
}

/// On iPad's canvas the list sits on a surface card.
private struct ListCard: ViewModifier {
    let isDrawn: Bool

    func body(content: Content) -> some View {
        if isDrawn {
            content
                .padding(EdgeInsets(top: Space.s3, leading: Space.s5, bottom: Space.s3, trailing: Space.s5))
                .background(Palette.surface, in: .rounded(Radius.card))
                .outerRing(Palette.fill2, width: 1, in: .rounded(Radius.card))
                .padding(.top, Space.s2)
        } else {
            content.padding(.top, 2)
        }
    }
}
