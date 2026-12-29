// The frame of a page whose top is a solid (docs/ios/port/
// 12-screens-trackers.md §7.2; `SolidHero.jsx`'s place in `Tracker.module.css`):
// a tracker's, yours or someone else's, and a challenge's. The system's bar has
// nothing behind it, so on a phone the colour runs up under the status bar, and
// its buttons are drawn for the colour until the page's own has gone under
// them. On iPad the head is a card at the top of the page's one column.
//
//     SolidPage(name, label: .brick) {
//         SolidHero(color: .brick, icon: .run, title: "Run", …).pageTitle()
//     } panel: {
//         …
//     }
//     .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Edit") { … } } }
//
// Leave `back` and `backActions` out of the hero: they are the bar's.

import SwiftUI
import TrackerKit

struct SolidPage<Head: View, Panel: View>: View {
    private let title: String
    private let sceneTitle: String
    private let label: TrackerLabel?
    private let head: Head
    private let panel: Panel
    @Environment(\.layoutMode) private var layout
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isUnderClock) private var isUnderClock
    @State private var headHeight: CGFloat = .infinity
    @State private var isOverSolid = true
    @State private var hasKeys = false
    /// A phone on its side has the camera at one end of its page, and as much
    /// room at the other.
    @State private var sides = EdgeInsets()

    /// - Parameters:
    ///   - title: What the back button of the page after this one says.
    ///   - sceneTitle: What the app switcher says, when it isn't the title.
    ///   - label: The solid's colour; `nil` for the neutral one a page has
    ///     while it loads.
    init(
        _ title: String, sceneTitle: String? = nil, label: TrackerLabel?, @ViewBuilder head: () -> Head,
        @ViewBuilder panel: () -> Panel
    ) {
        self.title = title
        self.sceneTitle = sceneTitle ?? title
        self.label = label
        self.head = head()
        self.panel = panel()
    }

    var body: some View {
        ScrollViewReader { scroller in
            page.environment(\.pageScroller, scroller)
        }
    }

    private var page: some View {
        let isPhone = layout == .phone, headEnd = headHeight - (isPhone ? 24 : 0)
        return ScrollView {
            // The same two views either way, in the page's column on iPad and
            // edge to edge on a phone: what is open in them stays when an
            // iPad's window is made narrower.
            PageBody(bleeds: isPhone) {
                measuredHead
                SolidPanel { panel }.surfaceTone(.page)
            }
            .padding(.top, isPhone ? 0 : Space.s2)
            .padding(.bottom, isPhone ? 0 : Space.s10)
        }
        .environment(\.solidBleed, isPhone ? sides : EdgeInsets())
        .onGeometryChange(for: EdgeInsets.self) {
            EdgeInsets(top: 0, leading: $0.safeAreaInsets.leading, bottom: 0, trailing: $0.safeAreaInsets.trailing)
        } action: { sides = $0 }
        .swipeActionsContainer()
        // A number pad has no key that puts it away.
        .scrollDismissesKeyboard(.immediately)
        // What is brought up over the keys would touch them.
        .safeAreaPadding(.bottom, hasKeys ? Space.s3 : 0)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in hasKeys = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in hasKeys = false }
        .onScrollGeometryChange(for: Bool.self) { scroll in
            // Half of the bar's own height still over the colour.
            scroll.contentOffset.y + scroll.contentInsets.top < headEnd + Size.target / 2
        } action: { _, over in
            isOverSolid = over
        }
        .background(isPhone ? Palette.page : Palette.canvas)
        .environment(\.routeHole, isPhone ? .page : .canvas)
        .subPage(title, sceneTitle: sceneTitle, saysSync: false)
        .toolbar {
            if isPhone {
                ToolbarItem(placement: .topBarTrailing) {
                    SyncStatusView().trackerLabel(label).surfaceTone(isBarOverSolid && label != nil ? .solid : .page)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        // The system's own edge over the colour is pale, and what the bar holds
        // is white: words in it ("Offline") could not be read.
        .scrollEdgeEffectHidden(barColor != nil, for: .top)
        .overlay(alignment: .top) { if let barColor { BarOverSolid(color: barColor) } }
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        // Said in both places: given nil, a bar keeps the white it had over the
        // colour, on the page's white.
        .toolbarColorScheme(barScheme, for: .navigationBar)
        .background { StatusBarWatch(scheme: barScheme).accessibilityHidden(true) }
    }

    /// White or ink over the colour, and the page's own past it.
    private var barScheme: ColorScheme? { layout == .phone ? (isBarOverSolid ? label?.barScheme : nil) ?? scheme : nil }

    /// A running clock's band is over the solid, behind the bar: pale, where
    /// what is drawn for the solid could not be read.
    private var isBarOverSolid: Bool { isOverSolid && !isUnderClock }

    /// The solid's, while the bar is over it.
    private var barColor: Color? { layout == .phone && isOverSolid ? label?.palette.solid : nil }

    /// On a phone the band's own 8 over its words is over the web's Back row, and the
    /// system's bar is that row here: it has its room already.
    private var measuredHead: some View {
        head.padding(.top, layout == .phone ? -Space.s2 : 0)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
    }
}

/// The colour behind the bar and the status bar. The head's words fade out just
/// under it, in room the head leaves empty at rest, rather than stop at a line.
private struct BarOverSolid: View {
    let color: Color

    var body: some View {
        Color.clear.frame(height: Space.s2)
            .background {
                VStack(spacing: 0) {
                    color
                    LinearGradient(colors: [color, color.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: Space.s2)
                }
                .ignoresSafeArea(edges: [.top, .horizontal])
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension TrackerLabel {
    /// What is drawn straight on its solid: white, or ink on mustard and on a
    /// pale colour of the owner's own (web D-37).
    var barScheme: ColorScheme { LabelTokens.colors(self).onSolid.light == NeutralTokens.white.light ? .dark : .light }
}
