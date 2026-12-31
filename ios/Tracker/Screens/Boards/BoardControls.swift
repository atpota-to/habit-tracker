// The board's tools (docs/ios/port/12-screens-trackers.md §5.2; artboards D5,
// DD3; `BoardControls.jsx`): which board, New board, a board's three dots, and
// the sheets they open.

import SwiftUI
import TrackerKit

/// One line of tools: at either end on a phone, together on iPad. What doesn't
/// fit goes to the next.
struct BoardToolsRow<Tools: View>: View {
    @ViewBuilder let tools: Tools
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s2) {
                    Group(subviews: tools) { each in
                        ForEach(each) { tool in
                            if tool.id != each.first?.id { Spacer(minLength: 0) }
                            tool.fixedSize()
                        }
                    }
                }
                wrapped
            }
            .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
            // The bare words bring 8 points of their own.
            .padding(EdgeInsets(top: 6, leading: -2, bottom: 0, trailing: -4))
        } else {
            wrapped.frame(minHeight: Size.target).padding(.bottom, Space.s2)
        }
    }

    private var wrapped: some View { FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) { tools } }
}

/// Which board: Your trackers, or one of your own.
struct BoardPicker: View {
    /// VoiceOver's, moved here once a board is made or deleted.
    let isHeard: AccessibilityFocusState<Bool>.Binding
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let boards = Dashboard.liveBoards(store.dashboards)
        SelectMenu(
            label: "Board", lead: layout == .phone ? nil : "Board", look: layout == .phone ? .bare : .outline,
            options: Dashboard.boardOptions(boards).map { SelectItem(value: $0.id, title: $0.label) },
            selection: Binding(
                get: { Dashboard.boardForKey(boards, router.trackersView.boardKey)?.uri ?? Dashboard.defaultBoard },
                // The scene keeps a record key, as the web's address does.
                set: { uri in show(boards.first { $0.uri == uri }) }))
            .accessibilityFocused(isHeard)
    }

    /// Your trackers and a board of yours each draw a picker of their own, so
    /// VoiceOver is put on the one that takes this one's place.
    private func show(_ board: DashboardRef?) {
        router.trackersView.showBoard(board?.rkey)
        let isHeard = isHeard
        Task { isHeard.wrappedValue = true }
    }
}

/// New board, beside the tools of Your trackers.
struct NewBoardButton: View {
    let controls: BoardControlsViewModel

    var body: some View {
        Button("New board") { controls.open(.new) }.buttonStyle(.concept(.text, size: .sm, icon: .plus))
    }
}

/// The three dots of one of your boards.
struct BoardMenu: View {
    let dashboard: DashboardRef
    let charts: Int
    /// The board as a post; nil when no chart on it may be posted.
    let post: SharePayload?
    let controls: BoardControlsViewModel

    var body: some View {
        MoreMenu(label: "More for \(Dashboard.boardName(dashboard))", items: items)
    }

    private var items: [MenuItem] {
        // View only past the free limit (D-43).
        var items = dashboard.overLimit == nil ? [MenuItem(title: "Rename the board") { controls.open(.rename(dashboard)) }] : []
        if let post { items.append(MenuItem(title: "Share to Bluesky") { controls.share(post) }) }
        items.append(MenuItem(title: "New board") { controls.open(.new) })
        items.append(MenuItem(title: "Delete the board", role: .destructive, separated: true) {
            controls.open(.delete(dashboard, charts: charts))
        })
        return items
    }
}

extension View {
    /// The sheets the controls open, over the whole Board screen.
    func boardSheets(_ controls: BoardControlsViewModel, isAtPicker: AccessibilityFocusState<Bool>.Binding) -> some View {
        modifier(BoardSheets(controls: controls, isAtPicker: isAtPicker))
    }
}

private struct BoardSheets: ViewModifier {
    @Bindable var controls: BoardControlsViewModel
    let isAtPicker: AccessibilityFocusState<Bool>.Binding
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts

    func body(content: Content) -> some View {
        content
            .onAppear { controls.bind(store: store, router: router, toasts: toasts) }
            .sheet(isPresented: $controls.isSheetUp, onDismiss: closed) {
                switch controls.sheet {
                case .new?: BoardNameSheet(controls: controls)
                case .rename(let board)?: BoardNameSheet(board: board, controls: controls)
                case .delete(let board, let charts)?: DeleteBoardSheet(board: board, charts: charts, controls: controls)
                case nil: EmptyView()
                }
            }
    }

    private func closed() {
        guard controls.closed() else { return }
        // With no board left there is no picker.
        if Dashboard.liveBoards(store.dashboards).isEmpty { router.focus.focusTitle() } else { isAtPicker.wrappedValue = true }
    }
}
