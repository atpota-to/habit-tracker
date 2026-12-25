// Trackers as a board (docs/ios/port/12-screens-trackers.md §4; artboards D5,
// DD3; `Board.jsx`): a tile for every tracker, grouped as the list is, for this
// week or the last. One of your own boards takes its place when the picker
// names one (`DashboardView`). What is drawn is `TrackersBoard`'s.

import GameController
import SwiftUI
import TrackerKit

struct BoardView: View {
    let now: Date
    /// The tile that has VoiceOver, or gets it back from the panel.
    let heardTile: AccessibilityFocusState<String?>.Binding
    /// A tile was pressed beside the panel.
    let onSelect: (String) -> Void
    @TrackersModel private var model
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout
    @State private var grouped = KeptGroups()
    @State private var kept = KeptWords<TileModel>()
    @State private var controls = BoardControlsViewModel()
    @AccessibilityFocusState private var isAtPicker: Bool

    var body: some View {
        let board = model.board(now: now, in: grouped)
        VStack(alignment: .leading, spacing: 0) {
            LoadNoticeView(notice: board.notice).padding(board.notice == nil ? EdgeInsets() : TrackersListView.noticeInsets)
            switch board.content {
            case .state(let state): ListStateView(state).padding(.top, Space.s4)
            case .pending(let why): BoardPending(why: why).padding(.top, Space.s4)
            case .board(let dashboard): DashboardView(dashboard: dashboard, now: now, controls: controls, isAtPicker: $isAtPicker)
            default:
                tools(board)
                content(board)
                if layout == .phone, !hasBoards, !board.onlyPicksBoards { NewBoardButton(controls: controls).padding(.top, Space.s3) }
            }
        }
        .boardSheets(controls, isAtPicker: $isAtPicker)
        .onChange(of: board.tiles, initial: true) { _, tiles in
            // Searched away while typing, focus stays in the field.
            if router.trackersView.keepSelection(in: tiles), router.trackersView.search.isEmpty { router.focus.focusTitle() }
        }
        .onChange(of: store.dashboards, initial: true) { model.dropGoneBoard() }
        .onChange(of: store.status) { model.dropGoneBoard() }
    }

    private var hasBoards: Bool { !Dashboard.liveBoards(store.dashboards).isEmpty }

    // MARK: The tools

    @ViewBuilder private func tools(_ board: TrackersBoard) -> some View {
        if board.onlyPicksBoards {
            // Nothing to group, show or chart: only the way to your boards.
            if hasBoards { BoardToolsRow { picker } }
        } else if layout == .phone {
            if hasBoards {
                BoardToolsRow {
                    picker
                    NewBoardButton(controls: controls)
                }
            }
            BoardToolsRow {
                WeekSelect()
                GroupSelect()
            }
        } else {
            BoardToolsRow {
                if hasBoards { picker }
                GroupSelect()
                WeekSelect()
                NewBoardButton(controls: controls)
            }
        }
    }

    private var picker: some View { BoardPicker(isHeard: $isAtPicker) }

    // MARK: The tiles

    @ViewBuilder private func content(_ board: TrackersBoard) -> some View {
        switch board.content {
        case .noMatch(let state): ListStateView(state).padding(.top, Space.s4)
        case .allArchived(let words):
            EmptyState(title: words.title, message: AllArchivedWords.board) {
                Button(words.seeThem) { router.trackersView.seeArchived() }.buttonStyle(.concept(.secondary))
            }
            .padding(.top, Space.s4)
        case .groups(let groups):
            let isLong = groups.reduce(0) { $0 + $1.trackers.count } > LongPage.over
            VStack(alignment: .leading, spacing: Space.s6) {
                ForEach(groups, id: \.key) { group in section(group, isLong: isLong) }
            }
            .padding(.top, Space.s3)
        case .state, .pending, .board: EmptyView()
        }
    }

    /// - Parameter isLong: The page holds more tiles than it keeps whole,
    ///   however few are in this group.
    private func section(_ group: BoardGroup, isLong: Bool) -> some View {
        let label = group.title ?? TrackersList.untitled, items = TrackerListItem.items(group.trackers)
        return VStack(alignment: .leading, spacing: 10) {
            if let title = group.title {
                FlowLayout(spacing: 10, lineSpacing: 2) {
                    Text(verbatim: title).type(.section).foregroundStyle(Palette.ink).heading(2)
                    let meta = TrackersBoard.meta(group)
                    if !meta.isEmpty { Text(verbatim: meta).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim) }
                }
                .padding(.leading, layout == .phone ? 6 : 4)
            }
            if isLong {
                LongBoard(label: label, items: items) { span(still($0.tracker)) } tile: { tile($0.tracker) }
            } else {
                Board(label: label) { ForEach(items) { tile($0.tracker) } }
            }
        }
    }

    /// A tracker's tile but for the clock that may be running on it.
    private func still(_ tracker: TrackerRef) -> TileModel {
        kept.words(for: model.facts(tracker, now: now, week: router.trackersView.week)) { model.tile($0, now: now) }
    }

    private func span(_ tile: TileModel) -> Int { BoardTileLook(tile, phone: layout == .phone).span }

    private func tile(_ tracker: TrackerRef) -> some View {
        let isBesidePanel = layout == .desktop, week = router.trackersView.week
        let still = still(tracker)
        // Its own clock alone, so a session running elsewhere redraws nothing.
        return ClockReader(of: tracker.uri) { clock in
            let runsHere = clock.running?.trackerUri == tracker.uri
            BoardTileView(
                tracker: tracker, model: runsHere ? model.tile(model.facts(tracker, now: now, clock: clock, week: week), now: now) : still,
                selected: isBesidePanel && router.trackersView.selection == tracker.uri,
                onSelect: isBesidePanel ? { press(tracker.uri) } : nil)
        }
        .accessibilityFocused(heardTile, equals: tracker.uri)
        .opens(.tracker(uri: tracker.uri, suffix: nil))
        .contextMenu { TrackerMenu(tracker: tracker) }
        // A clock's timeline doesn't pass the tile's own on.
        .boardSpan(span(still))
    }

    /// A tile shows its tracker in the panel. With Command, Control or Shift
    /// held it opens the page, as a link would.
    private func press(_ uri: String) {
        if HeldKeys.isModified { router.openTracker(uri) } else { onSelect(uri) }
    }
}

/// Command, Control or Shift, held on a keyboard at the moment of a press.
private enum HeldKeys {
    @MainActor static var isModified: Bool {
        guard let keys = GCKeyboard.coalesced?.keyboardInput else { return false }
        return [GCKeyCode.leftGUI, .rightGUI, .leftControl, .rightControl, .leftShift, .rightShift]
            .contains { keys.button(forKeyCode: $0)?.isPressed == true }
    }
}

/// Which week the tiles show.
private struct WeekSelect: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        @Bindable var router = router
        SelectMenu(
            label: "Show", lead: layout == .phone ? nil : "Show", look: layout == .phone ? .bare : .outline,
            options: TrackersViewState.Week.allCases.map { SelectItem(value: $0, title: $0.label) }, selection: $router.trackersView.week)
    }
}

/// A linked board that isn't in the store yet (§4.5): in place of the tools and
/// the tiles, in the grid they will take.
private struct BoardPending: View {
    let why: MissingState
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if let words = TrackersViewState.pendingWords(why) {
            MissingRecordView(why: why == .offline ? .offline : .failed, title: words.title, message: words.text, action: {
                Button(TrackersViewState.boardWayOn) { router.trackersView.showBoard(nil) }.buttonStyle(.concept(.secondary, size: .sm))
            })
        } else {
            LoadingRegion(label: TrackersViewState.boardLoadingLabel) {
                Board(label: TrackersViewState.boardLoadingLabel) {
                    ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: layout == .phone ? 150 : 140, radius: Radius.card) }
                }
            }
        }
    }
}
