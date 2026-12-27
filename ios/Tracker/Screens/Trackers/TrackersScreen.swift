// Trackers (docs/ios/port/12-screens-trackers.md §1.3, §2 to §4; `Trackers.jsx`,
// `Board.jsx`): one screen, as a list or as a board. Which it is, the grouping,
// the search and the tracker beside the board are the router's
// (`AppRouter.trackersView`), so both views share them and nothing is pushed.

import SwiftUI
import TrackerKit

struct TrackersScreen: View {
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSearchOpen = false
    /// The area whose Open on Trackers led here, until its heading is drawn.
    @State private var arriving: String?
    /// Counts the presses on the tile that is up already: the panel's title
    /// takes VoiceOver again.
    @State private var asked = 0
    /// The page's own width: all of it, while the panel lies over the page.
    @State private var pageWidth: CGFloat = 0
    @FocusState private var isSearching: Bool
    @AccessibilityFocusState private var heardTile: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TrackersHeader(isSearchOpen: $isSearchOpen, isSearching: $isSearching)
                    PageBody(wide: isBoard) {
                        if layout == .phone { TrackersPhoneTop(isSearchOpen: $isSearchOpen, isSearching: $isSearching) }
                        MinuteClock { now in
                            if isBoard {
                                BoardView(now: now, heardTile: $heardTile, onSelect: select)
                            } else {
                                TrackersListView(now: now, arriving: $arriving, scroller: scroller)
                            }
                        }
                    }
                    .padding(.top, layout == .phone ? Space.s4 : Space.s5)
                    .padding(.bottom, Space.s10)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .swipeActionsContainer()
            .scrollDismissesKeyboard(.immediately)
            .pullsToRefresh { await store.refresh() }
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { pageWidth = $0 }
        .placePage("Trackers")
        .shortcutSearch($isSearching)
        // One that came with the page, from Siri: the phone's field is there only once it is opened.
        .onChange(of: router.trackersView.query, initial: true) { _, query in if !query.isEmpty { isSearchOpen = true } }
        .inspector(isPresented: Binding(get: { selected != nil }, set: { heardTile = router.trackersView.systemPanel(isShown: $0) })) {
            if let selected {
                BoardInspector(tracker: selected, onClose: close, escapeCloses: !isSearching).id("\(selected.uri) \(asked)")
                    .inspectorColumnWidth(Size.inspectorW)
            }
        }
        .background { underStatusBar }
        .saysLoadError(store.status == .error)
        .onAppear(perform: arrive)
        .onChange(of: router.path(of: .trackers).isEmpty) { arrive() }
        .onChange(of: layout) { if layout == .phone { router.trackersView.becameCompact() } }
    }

    /// An inspector keeps the page and the panel out of the status bar's strip,
    /// which showed the system's white over the canvas: each runs up under it,
    /// and so does the shade over the page when the panel lies on it (upright).
    private var underStatusBar: some View {
        GeometryReader { place in
            let isOver = selected != nil && pageWidth > place.size.width - Size.inspectorW / 2
            HStack(spacing: 0) {
                (layout == .phone ? Palette.page : Palette.canvas)
                    .overlay(Color.black.opacity(isOver ? colorScheme == .dark ? 0.48 : 0.2 : 0))
                if selected != nil { Palette.surface.frame(width: Size.inspectorW).transition(reduceMotion ? .opacity : .move(edge: .trailing)) }
            }
            .animation(.default, value: selected != nil)
        }
        .ignoresSafeArea()
    }

    private var isBoard: Bool { router.trackersView.mode == .board }

    // MARK: The panel (§4.6)

    /// The tracker beside the board, on iPad alone.
    private var selected: TrackerRef? {
        guard layout == .desktop, let uri = router.trackersView.selection else { return nil }
        return store.trackers.first { $0.uri == uri }
    }

    private func select(_ uri: String) {
        if router.trackersView.select(uri) == .refocus, UIAccessibility.isVoiceOverRunning { asked += 1 }
    }

    /// Focus goes back to the tile that opened it.
    private func close() { heardTile = router.trackersView.closePanel() }

    // MARK: Coming from an area (§2.8)

    private func arrive() {
        guard router.path(of: .trackers).isEmpty, let area = router.hints.takeArea() else { return }
        arriving = area
        // A search for something else might leave its heading out.
        router.trackersView.query = ""
        isSearchOpen = false
    }
}
