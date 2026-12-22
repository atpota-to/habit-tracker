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

/// A flow's way out. On iPad its word shows, and `accessibilityLabel` starts
/// with that word: "Leave the check-in. Answers so far are saved".
struct FocusExit {
    var label: String
    var accessibilityLabel: String?
    var run: () -> Void

    init(_ label: String, accessibilityLabel: String? = nil, run: @escaping () -> Void) {
        self.label = label
        self.accessibilityLabel = accessibilityLabel
        self.run = run
    }
}

nonisolated enum FocusSurface: Sendable {
    /// Every flow but one: the page, the canvas on iPad.
    case light
    /// The check-in's own dark page.
    case checkin
}

extension EnvironmentValues {
    /// The theme the app is drawn in. A check-in's page is dark in both, so its
    /// cover asks for the dark status bar and hands this back to what it holds.
    @Entry var pageColorScheme: ColorScheme = .light
}

struct FocusScreen<Progress: View, Content: View>: View {
    private let name: String
    private let surface: FocusSurface
    private let exit: FocusExit?
    private let title: String?
    private let step: String?
    private let context: String?
    private let progress: Progress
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
    init(
        _ name: String, surface: FocusSurface = .light, exit: FocusExit?, title: String? = nil, step: String? = nil,
        context: String? = nil, @ViewBuilder content: () -> Content,
        @ViewBuilder progress: () -> Progress = { EmptyView() }
    ) {
        self.name = name
        self.surface = surface
        self.exit = exit
        self.title = title
        self.step = step
        self.context = context
        self.content = content()
        self.progress = progress()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .pageEnd()
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    // Chrome, as a navigation bar's title: it stops growing
                    // before its words would be cut, and the page's heading
                    // goes on.
                    bar.dynamicTypeSize(...DynamicTypeSize.xxxLarge).checkinBar(surface == .checkin)
                    // A toast that stays sits here on a phone.
                    if surface == .checkin, let hold = edges?.hold, hold > 0 { Color.clear.frame(height: hold).accessibilityHidden(true) }
                    // Flows are where most writes happen, so the sync words have
                    // a line here at both sizes.
                    SyncStatusView().padding(.top, Space.s3).padding(.horizontal, Space.gutter)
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

    private var page: Color {
        switch surface {
        case .checkin: Palette.checkinPage
        case .light: layout == .phone ? Palette.page : Palette.canvas
        }
    }

    private var hasProgress: Bool { Progress.self != EmptyView.self }
    private var dim: Color { surface == .checkin ? Palette.checkinDim : Palette.dim }

    @ViewBuilder private var bar: some View {
        if layout == .phone {
            HStack(spacing: Space.s2) {
                exitButton.frame(minWidth: Size.target)
                centre.frame(maxWidth: .infinity)
                HStack(spacing: 0) { count }.frame(minWidth: Size.target, alignment: .trailing)
            }
            .padding(EdgeInsets(top: 10, leading: 6, bottom: 0, trailing: 12))
        } else if surface == .checkin {
            HStack(spacing: Space.s6) {
                exitButton.fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Space.s3) {
                    centre
                    count
                }
                .frame(maxWidth: 640).layoutPriority(1)
                contextWords.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.top, Space.s6)
            .padding(.horizontal, Space.s10)
        } else {
            HStack(spacing: Space.s4) {
                exitButton.fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                centre
                HStack(spacing: Space.s3) {
                    contextWords
                    count
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, Space.s6)
            .frame(minHeight: 64)
            .background { Palette.surface.ignoresSafeArea(edges: .top) }
            .hairline()
        }
    }

    @ViewBuilder private var centre: some View {
        if hasProgress {
            progress
        } else if let title {
            Text(verbatim: title).type(.buttonSm).lineLimit(1)
        } else {
            Color.clear.frame(height: 1).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var count: some View {
        if let step {
            Text(verbatim: step).type(.secondary, weight: .bold).foregroundStyle(dim).lineLimit(1).fixedSize()
                .accessibilityHidden(hasProgress)
        }
    }

    @ViewBuilder private var contextWords: some View {
        if let context {
            Text(verbatim: context).type(.rowSm, weight: .bold).foregroundStyle(dim).lineLimit(1)
        }
    }

    @ViewBuilder private var exitButton: some View {
        if let exit {
            Button(action: exit.run) {
                HStack(spacing: Space.s2) {
                    ConceptIconView(.close, size: 20)
                    if layout == .desktop {
                        Text(verbatim: exit.label).type(.rowSm, weight: .bold)
                        KbdHint("Esc")
                    }
                }
                .padding(.leading, layout == .phone ? 0 : 8)
                .padding(.trailing, layout == .phone ? 0 : 12)
            }
            .buttonStyle(BarButtonStyle())
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(Text(verbatim: exit.accessibilityLabel ?? exit.label))
            .accessibilityShowsLargeContentViewer {
                ConceptIconView(.close)
                Text(verbatim: exit.label)
            }
        }
    }
}

/// Words or an icon 44 high in a bar, in the colour of where it sits.
struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: Size.target, minHeight: Size.target)
            .contentShape(.rounded(Radius.chip))
            .pressState(configuration.isPressed, in: .rounded(Radius.chip))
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
