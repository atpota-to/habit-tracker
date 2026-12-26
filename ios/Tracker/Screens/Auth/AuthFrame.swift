// The frame of the two sign-in pages (docs/ios/port/
// 11-screens-home-checkin.md §11; `src/screens/auth/AuthFrame.jsx`): one
// column under the system's bar, with the app's mark, the page's title and
// what goes with it. On a phone the words stand 6 inside the fields' edge, as
// the landing's do; on iPad the column is a card in the middle of the canvas.
//
// A page in steps names the one on show: its title and what follows it slide
// in as one, from the top of the page, and VoiceOver goes to the title.

import SwiftUI
import TrackerKit

/// The way back at the top of a sign-in page.
enum AuthWayBack {
    /// The system's own: to the page that opened this one.
    case system
    /// To the step before, on the same page.
    case step(() -> Void)
    /// Over nothing, a link's own page: "What is [App name]?" to the landing.
    case landing(() -> Void)
}

struct AuthFrame<Content: View>: View {
    private let title: String
    private let lede: String?
    private let step: AnyHashable?
    private let wentBack: Bool
    private let wayBack: AuthWayBack
    private let takesFocus: Bool
    private let content: Content

    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - step: The step on show, for a page in steps.
    ///   - wentBack: Whether the last step was a step back, which slides in
    ///     from the other side.
    ///   - takesFocus: VoiceOver begins at the title: the page took the place
    ///     of another without a press on a link to it.
    init(
        title: String, lede: String? = nil, step: AnyHashable? = nil, wentBack: Bool = false,
        wayBack: AuthWayBack = .system, takesFocus: Bool = false, @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.lede = lede
        self.step = step
        self.wentBack = wentBack
        self.wayBack = wayBack
        self.takesFocus = takesFocus
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                column
                    // Wider for the largest text, or a word stands on each line.
                    .frame(maxWidth: textSize.isAccessibilitySize ? 640 : 440, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, layout == .phone ? Space.gutter : Space.s8)
                    .padding(.top, layout == .phone ? Space.s3 : Space.s8)
                    .padding(.bottom, Space.s4)
                    .id(Self.top)
            }
            // The page brings what is typed clear of the keyboard, but not the
            // box round it.
            .safeAreaPadding(.bottom, Space.s4)
            .defaultScrollAnchor(layout == .phone ? .top : .center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background(layout == .phone ? Palette.page : Palette.canvas)
            .onChange(of: step) {
                page.scrollTo(Self.top, anchor: .top)
                isTitleFocused = true
            }
            .onAppear { if takesFocus { isTitleFocused = true } }
        }
        // The page says for itself that it is offline.
        .subPage(title, saysSync: false)
        .modifier(WayBack(wayBack: wayBack))
    }

    private static var top: String { "top" }

    /// One view for both, so a window made narrower keeps what is typed in it.
    private var column: some View {
        let isPhone = layout == .phone
        return VStack(alignment: .leading, spacing: Space.s5) {
            BrandMark().authInset()
            VStack(alignment: .leading, spacing: Space.s5) {
                VStack(alignment: .leading, spacing: Space.s2) {
                    Text(verbatim: title).type(.title)
                        .heading(1)
                        .pageTitle()
                        .accessibilityFocused($isTitleFocused)
                    if let lede { Text(verbatim: lede).type(.body).foregroundStyle(Palette.dim) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .authInset()
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(step)
            .transition(reduceMotion ? .identity : .stepSlide(wentBack ? .leading : .trailing))
        }
        .foregroundStyle(Palette.ink)
        .padding(isPhone ? 0 : Space.s8)
        .background(isPhone ? .clear : Palette.surface, in: .rounded(Radius.cardLarge))
        .outerRing(isPhone ? .clear : Palette.fill2, width: 1, in: .rounded(Radius.cardLarge))
    }
}

private struct WayBack: ViewModifier {
    let wayBack: AuthWayBack
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        switch wayBack {
        case .system: content
        case .step(let back):
            content
                .navigationBarBackButtonHidden()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: back) { Label("Back", systemImage: "chevron.backward") }
                    }
                }
        case .landing(let open):
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // Words alone, as over a public page (`PublicLayout`).
                    BackLink(LandingLink.title, link: true, target: .perform(open)).fixedSize()
                        .accessibilityShowsLargeContentViewer()
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }
}

extension View {
    /// Words on a sign-in page: 22 in on a phone, where fields and buttons are
    /// 16 in; on iPad's card everything has one edge.
    func authInset() -> some View { modifier(AuthInset()) }
}

private struct AuthInset: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        content.padding(.horizontal, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
    }
}

/// Small words under or between a sign-in page's controls.
struct AuthNote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text).type(.caption, weight: .regular).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .authInset()
    }
}

/// What went wrong, in a box ringed in ink, never red, and said aloud when it
/// comes.
struct AuthAlert<Action: View>: View {
    private let text: String
    private let turn: Int
    private let action: Action

    /// - Parameters:
    ///   - turn: Counts the presses that say the same words again, each of
    ///     which is said aloud.
    ///   - action: A text button after the words.
    init(_ text: String, turn: Int = 0, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.text = text
        self.turn = turn
        self.action = action()
    }

    var body: some View {
        HStack(alignment: .top, spacing: Space.s2) {
            ConceptIconView(.alert, size: 16, relativeTo: .subheadline).padding(.top, 2)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: text).type(.secondary, weight: .semibold)
                    .fixedSize(horizontal: false, vertical: true)
                action
                    .buttonStyle(.concept(.text, size: .sm))
                    // Its words start where the sentence does.
                    .padding(.leading, -Space.s2)
                    .padding(.bottom, -Space.s3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Space.s3)
        .padding(.horizontal, Space.s4)
        .foregroundStyle(Palette.ink)
        .background(Palette.sunken, in: .rounded(Radius.field))
        .innerRing(Palette.ink, width: 1.5, in: .rounded(Radius.field))
        .onAppear { say() }
        .onChange(of: text) { say() }
        .onChange(of: turn) { say() }
    }

    private func say() { AccessibilityNotification.Announcement(text).post() }
}

#Preview("AuthFrame") {
    NavigationStack {
        AuthFrame(title: "Sign in", lede: "Use your Bluesky account, or any Atmosphere account.") {
            AuthAlert("Couldn’t look up @a.test just now.") { Button("Continue anyway") {} }
            Button("Continue") {}.buttonStyle(.concept(.primary, full: true))
            AuthNote("New to the Atmosphere?")
        }
    }
    .environment(AppRouter(overlays: OverlayCenter()))
}
