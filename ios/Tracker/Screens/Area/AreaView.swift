// An area's page (docs/ios/port/12-screens-trackers.md §3.4, §3.5, §3.7;
// `src/screens/area/Area.jsx`, `Area.module.css`): what it holds, in its own
// order, each tracker as Trackers draws it and each challenge as Groups does,
// then who can see the private ones. Edit is the page's own mode: up, down and
// out, and what else to add. More has its details and its end.
//
// A tracker kept in your private space is drawn like the rest, with one line
// under the list; one that can't be read here is counted, not named.

import SwiftUI
import TrackerKit

struct AreaView: View {
    @State private var model: AreaViewModel
    @Binding private var isLeaving: Bool
    @State private var isEditing = false
    @State private var sheet: AreaSheet?
    /// Said once Add's sheet has gone, whose going would cut it off.
    @State private var added: String?
    /// Where the button that was pressed has gone, and focus goes instead.
    @FocusState private var focused: AreaFocus?
    @AccessibilityFocusState private var heard: AreaFocus?
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route
    @Environment(\.layoutMode) private var layout

    /// - Parameter isLeaving: Set as its area is deleted, so the address keeps
    ///   this page up until it has gone.
    init(_ social: SocialContext, uri: String, isLeaving: Binding<Bool>) {
        _model = State(initialValue: AreaViewModel(social, uri: uri))
        _isLeaving = isLeaving
    }

    var body: some View {
        ZStack {
            if let content = model.content { page(content) }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func page(_ content: AreaContent) -> some View {
        let area = content.area
        return AreaFrame {
            SubPageHeader(area.name, description: area.description.isEmpty ? nil : area.description)
            // On a line of their own: beside Back, Edit and More they would run
            // off a phone. iPad's are in the sidebar.
            if layout == .phone { SyncStatusView().padding(.top, Space.s3).padding(.horizontal, Space.gutterTitle) }
        } content: {
            if let notice = content.notice {
                LoadNoticeView(notice: notice).padding(EdgeInsets(top: Space.s2, leading: 6, bottom: Space.s4, trailing: -4))
            }
            if !area.reading.isEmpty {
                Text(verbatim: area.reading).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .frame(minHeight: 24)
                    .padding(EdgeInsets(top: 0, leading: inset, bottom: Space.s2, trailing: 6))
            }
            if area.isEmpty {
                EmptyState(title: AreaEdit.emptyTitle) {
                    Button("Add") { sheet = .add }
                        .buttonStyle(.concept(.secondary, icon: .plus))
                        .modifier(TakesFocus(.add, $focused, $heard))
                }
                .padding(.top, Space.s2)
            } else if !content.rows.isEmpty || isEditing {
                members(content).listCard()
            }
            if let line = area.privateLine {
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: line) }
                    .padding(EdgeInsets(top: Space.s4, leading: inset, bottom: 0, trailing: 6))
            }
            if let line = content.setAside {
                Text(verbatim: line).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(EdgeInsets(top: area.privateLine == nil ? Space.s4 : Space.s2, leading: inset, bottom: 0, trailing: 6))
            }
        }
        .toolbar { tools(content) }
        .subPage(area.name, saysSync: false)
        .modifier(TryRefresh())
        .sheet(item: $sheet, onDismiss: sayAdded) { sheet in
            switch sheet {
            case .add: AddToAreaSheet(model: model, area: area.name) { added = $0 }
            case .details: AreaDetailsSheet(model: model, folder: content.folder)
            case .delete: DeleteAreaSheet(question: area.deleteQuestion, delete: delete)
            }
        }
    }

    /// The rows bring 6 of their own, which iPad's card stands outside.
    private var inset: CGFloat { layout == .phone ? 6 : 0 }

    // MARK: The bar

    @ToolbarContentBuilder private func tools(_ content: AreaContent) -> some ToolbarContent {
        if !content.area.isEmpty || isEditing {
            ToolbarItem(placement: .topBarTrailing) {
                Button { isEditing.toggle() } label: { Text(verbatim: isEditing ? "Done" : "Edit").type(.rowSm) }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            MoreMenu(label: "More for \(content.area.name)", items: [
                MenuItem(title: "Edit details", icon: .edit) { sheet = .details },
                MenuItem(title: "Open on Trackers", icon: .arrowRight) {
                    router.hints.showArea(content.folder.uri)
                    router.openAreas()
                },
                MenuItem(title: "Delete area", icon: .close, role: .destructive, separated: true) { sheet = .delete },
            ])
        }
    }

    // MARK: What it holds

    @ViewBuilder private func members(_ content: AreaContent) -> some View {
        if isEditing {
            VStack(alignment: .leading, spacing: 0) {
                if !content.rows.isEmpty {
                    AreaEditList(model: model, name: content.area.name, rows: content.rows, focused: $focused, heard: $heard, remove: remove)
                }
                Button(AreaEdit.addMembers) { sheet = .add }
                    .buttonStyle(.concept(.text, size: .sm, icon: .plus))
                    .modifier(TakesFocus(.add, $focused, $heard))
                    .padding(.top, Space.s2)
                    .padding(.bottom, Space.s1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hairline(.top, content.rows.isEmpty ? .clear : Palette.rule)
            }
        } else {
            MinuteClock { now in AreaMembersList(name: content.area.name, rows: content.rows, now: now) }
        }
    }

    // MARK: What it does

    private func remove(_ uri: String) {
        guard let next = model.remove(uri) else { return }
        let rows = model.content?.rows ?? []
        let target: AreaFocus = switch next {
        case .remove(let index) where rows.indices.contains(index): .remove(rows[index].id)
        case .remove, .add: .add
        }
        Task {
            // Once the rows have closed up.
            try? await Task.sleep(for: .milliseconds(50))
            focused = target
            heard = target
        }
    }

    private func delete() {
        sheet = nil
        isLeaving = true
        model.delete {
            router.openAreas()
            // Opened from another place, it is at the top of that one's pages.
            if let route { router.drop(route) }
        }
    }

    private func sayAdded() {
        guard let words = added else { return }
        added = nil
        Task {
            // Said at once, it would be cut off by focus coming back.
            try? await Task.sleep(for: .milliseconds(500))
            AccessibilityNotification.Announcement(words).post()
        }
    }
}

/// What focus goes to after a row is taken out.
enum AreaFocus: Hashable {
    /// The Remove of the row with this URI.
    case remove(String)
    case add
}

private struct TakesFocus: ViewModifier {
    let value: AreaFocus
    let focused: FocusState<AreaFocus?>.Binding
    let heard: AccessibilityFocusState<AreaFocus?>.Binding

    init(_ value: AreaFocus, _ focused: FocusState<AreaFocus?>.Binding, _ heard: AccessibilityFocusState<AreaFocus?>.Binding) {
        self.value = value
        self.focused = focused
        self.heard = heard
    }

    func body(content: Content) -> some View {
        content.focused(focused, equals: value).accessibilityFocused(heard, equals: value)
    }
}

// MARK: - As it reads

private struct AreaMembersList: View {
    let name: String
    let rows: [AreaRow]
    let now: Date
    @State private var kept = KeptWords<TrackersViewModel.RowWords>()
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                switch row.content {
                case .tracker(let tracker): TrackerListRow(tracker: tracker, now: now, isLast: row.isLast, kept: kept)
                case .challenge(let item, _): ChallengeRow(item: item, now: now, compact: true).hairline(.bottom, rule(row))
                case .loading: SkeletonRow().padding(6).hairline(.bottom, rule(row))
                case .unread(let item): UnreadRow(item: item, online: sync.online, compact: true).hairline(.bottom, rule(row))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: name))
    }

    private func rule(_ row: AreaRow) -> Color { row.isLast ? .clear : Palette.rule }
}

// MARK: - As it is edited

private struct AreaEditList: View {
    let model: AreaViewModel
    let name: String
    let rows: [AreaRow]
    let focused: FocusState<AreaFocus?>.Binding
    let heard: AccessibilityFocusState<AreaFocus?>.Binding
    let remove: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                AreaEditRow(row: row, focused: focused, heard: heard, move: { say(model.move(row.id, up: $0)) }, remove: { remove(row.id) })
                    .hairline(.bottom, row.isLast ? .clear : Palette.rule)
            }
            .reorderable()
        }
        .reorderContainer(for: AreaRow.self) { change in
            guard let moved = change.sources.first else { return }
            say(model.drop(moved, before: change.destination.position.next))
        }
        .animation(Motion.card.unless(reduceMotion), value: rows.map(\.id))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "\(name), in order"))
    }

    private func say(_ words: String?) {
        if let words { AccessibilityNotification.Announcement(words).post() }
    }
}

/// Its icon and name, then up, down and out. Holding it drags it, and a swipe
/// takes it out.
private struct AreaEditRow: View {
    let row: AreaRow
    let focused: FocusState<AreaFocus?>.Binding
    let heard: AccessibilityFocusState<AreaFocus?>.Binding
    let move: (_ up: Bool) -> Void
    let remove: () -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // At the largest text the buttons go under the name.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
        layout {
            HStack(spacing: Space.s3) {
                icon
                Text(verbatim: row.name).type(.row, weight: .bold).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text(verbatim: row.place))
            .accessibilityActions {
                if !row.isFirst { Button("Move up") { move(true) } }
                if !row.isLast { Button("Move down") { move(false) } }
            }
            HStack(spacing: Space.s2) {
                // An end is said, and the button stays: focus is on it.
                IconButton(label: "Move \(row.name) up", icon: .chevronDown, variant: .bare, iconSize: 18, waits: row.isFirst) { move(true) }
                    .rotationEffect(.degrees(180))
                    .accessibilityHint(Text(verbatim: row.isFirst ? row.place : ""))
                IconButton(label: "Move \(row.name) down", icon: .chevronDown, variant: .bare, iconSize: 18, waits: row.isLast) { move(false) }
                    .accessibilityHint(Text(verbatim: row.isLast ? row.place : ""))
                IconButton(label: "Remove \(row.name)", icon: .close, variant: .bare, iconSize: 18, action: remove)
                    .modifier(TakesFocus(.remove(row.id), focused, heard))
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(EdgeInsets(top: 7, leading: 6, bottom: 7, trailing: 0))
        .frame(minHeight: 58)
        .modifier(TrySwipe(row: row, remove: remove))
    }

    private var icon: RowIcon {
        switch row.content {
        case .tracker(let tracker):
            RowIcon(icon: ConceptIcon(TrackerGlyph.name(for: tracker)), color: TrackerLabels.colorIdOf(tracker), size: .s32)
        case .challenge(let item, let challenge):
            RowIcon(
                icon: ConceptIcon(ChallengeRowReading.glyph(challenge.challenge, tracker: item.tracker)),
                color: ChallengeRowReading.color(challenge, tracker: item.tracker, trackers: store.trackers), size: .s32)
        case .loading, .unread: RowIcon(icon: .trophy, size: .s32, tone: .neutral)
        }
    }
}

// EXPERIMENT, never committed.
private struct TrySwipe: ViewModifier {
    let row: AreaRow
    let remove: () -> Void
    func body(content: Content) -> some View {
        if ProcessInfo.processInfo.arguments.contains("-tryNoSwipe") { content } else {
            content.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Remove", role: .destructive, action: remove).accessibilityLabel(Text(verbatim: "Remove \(row.name)"))
            }
        }
    }
}
private struct TryRefresh: ViewModifier {
    @Environment(TrackerStore.self) private var store
    func body(content: Content) -> some View {
        if ProcessInfo.processInfo.arguments.contains("-tryNoRefresh") { content } else { content.refreshable { await store.refresh() } }
    }
}
