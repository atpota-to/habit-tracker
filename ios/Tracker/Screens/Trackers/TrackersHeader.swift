// The top of Trackers (docs/ios/port/12-screens-trackers.md §2.2, §2.3;
// `TrackersTop.jsx`, `ViewSwitch.jsx`). On a phone: the title with Search and
// New, then the search field once it is opened and the List | Board switch
// across the width. On iPad the field and the switch stand beside the title,
// and New tracker is the sidebar's.

import SwiftUI
import TrackerKit

struct TrackersHeader: View {
    @Binding var isSearchOpen: Bool
    let isSearching: FocusState<Bool>.Binding
    @Environment(AppRouter.self) private var router
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(\.layoutMode) private var layout
    @Environment(\.searchFocus) private var searchFocus
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        TabRootHeader("Trackers", measure: router.trackersView.mode == .list ? TrackersListView.measure : nil, wrapsActions: true) {
            if layout == .phone {
                IconButton(label: Self.search, icon: .search, action: toggleSearch)
                    .accessibilityValue(ExpandedWords.of(isSearchOpen))
                Button("New") { router.openCreate() }
                    .buttonStyle(.concept(.primary, size: .sm, pill: true, icon: .plus))
            } else {
                if textSize.isAccessibilitySize {
                    // Under the title, and one under the other: the field's
                    // words need the width.
                    VStack(alignment: .leading, spacing: Space.s2) {
                        field
                        ViewSwitch(stretch: false)
                    }
                } else {
                    field.modifier(TrackersSearchWidth())
                    ViewSwitch(stretch: false)
                }
            }
        }
        // A phone's field is there only once it is opened, and takes the focus as it comes.
        .shortcuts([Shortcut("/", "Search") {
            guard layout == .phone, !isSearchOpen else { return searchFocus() ? .handled : .ignored }
            isSearchOpen = true
            return .handled
        }])
    }

    static let search = "Search trackers"

    private var field: some View {
        TrackersSearchField(size: .sm, kbd: device.keyboardShortcuts ? "/" : nil, isSearching: isSearching)
    }

    private func toggleSearch() {
        if isSearchOpen { router.trackersView.query = "" }
        isSearchOpen.toggle()
    }
}

/// The header's search on iPad, and its shape while the app starts: 18% of the
/// window, the sidebar in it, so the title stays whole.
struct TrackersSearchWidth: ViewModifier {
    /// Room for its words beside the key's, at the reader's text size. The
    /// web's 180 cuts the last letter off.
    @ScaledMetric(relativeTo: .callout) private var least = 192.0

    func body(content: Content) -> some View {
        content.containerRelativeFrame(.horizontal) { width, _ in max(min((width + Size.sidebarW) * 0.18, 320), least) }
    }
}

/// Under the title on a phone: the search field once it is opened, then the
/// switch.
struct TrackersPhoneTop: View {
    @Binding var isSearchOpen: Bool
    let isSearching: FocusState<Bool>.Binding
    @Environment(AppRouter.self) private var router

    var body: some View {
        if isSearchOpen {
            TrackersSearchField(size: .md, kbd: nil, isSearching: isSearching)
                .padding(.bottom, Space.s3)
                .onAppear { isSearching.wrappedValue = true }
                .onKeyPress(.escape) {
                    guard router.trackersView.query.isEmpty else { return .ignored }
                    isSearchOpen = false
                    return .handled
                }
        }
        ViewSwitch(stretch: true)
    }
}

private struct TrackersSearchField: View {
    let size: SearchFieldSize
    let kbd: String?
    let isSearching: FocusState<Bool>.Binding
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        ConceptSearchField(label: TrackersHeader.search, text: $router.trackersView.query, prompt: TrackersHeader.search, size: size,
                           kbd: kbd, onClear: {})
            .focused(isSearching)
            .submitLabel(.search)
            // As a browser's own search field does.
            .onKeyPress(.escape) {
                guard !router.trackersView.query.isEmpty else { return .ignored }
                router.trackersView.query = ""
                return .handled
            }
    }
}

/// List | Board (§1.3).
private struct ViewSwitch: View {
    let stretch: Bool
    @Environment(AppRouter.self) private var router

    var body: some View {
        Segmented(
            kind: .nav, items: [SegmentItem(value: TrackersViewState.Mode.list, title: "List"), SegmentItem(value: .board, title: "Board")],
            selection: router.trackersView.mode, onChange: { router.trackersView.mode = $0 }, label: "View", stretch: stretch)
    }
}
