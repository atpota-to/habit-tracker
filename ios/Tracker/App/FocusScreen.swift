// A flow's page (docs/ios/port/11-screens-home-checkin.md §2.5;
// `src/app/FocusLayout.jsx`, `src/ui/shell/FocusBar.jsx`): the way out, then
// progress or the flow's name, then the count, over a page with no tabs and no
// sidebar. Its cover never closes by a swipe: the way out is the button, and
// Esc.
//
//     FocusScreen("New tracker", exit: FocusExit("Cancel") { … }, title: "New tracker", step: "1 of 4") {
//         FocusColumn { … }
//     }

import SwiftUI
import TrackerKit

extension EnvironmentValues {
    /// The theme the app is drawn in. A check-in's page is dark in both, so its
    /// cover asks for the dark status bar and hands this back to what it holds.
    @Entry var pageColorScheme: ColorScheme = .light
}

struct FocusScreen<Progress: View, Content: View, PhoneBar: View>: View {
    private let name: String
    private let surface: FocusSurface
    private let exit: FocusExit?
    private let title: String?
    private let step: String?
    private let context: String?
    private let progress: Progress
    private let phoneBar: PhoneBar
    private let content: Content
    @Environment(\.layoutMode) private var layout
    @Environment(\.pageColorScheme) private var pageColorScheme
    @Environment(\.pageEdges) private var edges

    /// - Parameters:
    ///   - name: What the flow calls itself in the app switcher.
    ///   - title: The bar's words when there is no progress.
    ///   - step: "3 of 6". VoiceOver hears it only where no progress says it.
    ///   - context: The right end of the bar on iPad: the check-in's name.
    ///   - content: Fills the page under the bar. `FocusColumn` is the usual one.
    ///   - progress: The bar's middle.
    ///   - phoneBar: A phone's own row in place of the bar, the sync words in
    ///     it: first run's.
    init(
        _ name: String, surface: FocusSurface = .light, exit: FocusExit?, title: String? = nil, step: String? = nil,
        context: String? = nil, @ViewBuilder content: () -> Content,
        @ViewBuilder progress: () -> Progress = { EmptyView() }, @ViewBuilder phoneBar: () -> PhoneBar = { EmptyView() }
    ) {
        self.name = name
        self.surface = surface
        self.exit = exit
        self.title = title
        self.step = step
        self.context = context
        self.content = content()
        self.progress = progress()
        self.phoneBar = phoneBar()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pageEnd()
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    if hasPhoneBar {
                        phoneBar
                    } else {
                        // Chrome, as a navigation bar's title: it stops growing
                        // before its words would be cut, and the page's heading
                        // goes on.
                        bar.dynamicTypeSize(...DynamicTypeSize.xxxLarge).checkinBar(surface == .checkin)
                        // A toast that stays sits here on a phone.
                        if surface == .checkin, let hold = edges?.hold, hold > 0 {
                            Color.clear.frame(height: hold).accessibilityHidden(true)
                        }
                        // Flows are where most writes happen, so the sync words
                        // have a line here at both sizes.
                        SyncStatusView().padding(.top, Space.s3).padding(.horizontal, Space.gutter)
                    }
                }
                // The page scrolls under it, and fades into it: within the room
                // every flow leaves over its first line, so nothing at rest is
                // dimmed.
                .background(page)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [page, page.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.fade).offset(y: Self.fade)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background { page.ignoresSafeArea() }
            .foregroundStyle(surface == .checkin ? Palette.checkinInk : Palette.ink)
            .surfaceTone(surface == .checkin ? .checkin : .page)
            .sceneTitle(name)
            .interactiveDismissDisabled(true)
            .environment(\.colorScheme, pageColorScheme)
            .preferredColorScheme(surface == .checkin ? .dark : pageColorScheme)
    }

    private static var fade: CGFloat { 10 }

    private var hasPhoneBar: Bool { layout == .phone && PhoneBar.self != EmptyView.self }

    private var page: Color {
        switch surface {
        case .checkin: Palette.checkinPage
        case .light: layout == .phone ? Palette.page : Palette.canvas
        }
    }

    private var bar: some View {
        FocusBar(surface: surface, layout: layout, exit: exit, title: title, step: step, context: context) { progress }
    }
}

/// A flow's column: the phone's gutter, a readable measure on iPad.
struct FocusColumn<Content: View>: View {
    private let content: Content
    @Environment(\.layoutMode) private var layout

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) { content }
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, layout == .phone ? Space.gutter : Space.s8)
                .padding(.top, layout == .phone ? Space.s6 : Space.s10)
                .padding(.bottom, layout == .phone ? Space.s8 : Space.s12)
                .frame(maxWidth: .infinity)
        }
    }
}
