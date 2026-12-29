// The frame of a page in the shell (docs/ios/port/11-screens-home-checkin.md
// §2.4; `src/app/Screen.jsx`): the header, then the content in the page's one
// column, scrolling together. A place's own page draws its title and up to two
// buttons and has no navigation bar; a page further in has the system's, whose
// title is hidden, with the large title in the page.
//
//     ScreenScaffold("Trackers") { … } actions: { … }
//     ScreenScaffold("Settings", isRoot: false) { … }
//
// A page with another top (a tracker's solid) scrolls by itself, and takes
// `.placePage(_:)` or `.subPage(_:)` for the bar and the names.

import SwiftUI
import TrackerKit

struct ScreenScaffold<Content: View, Actions: View>: View {
    private let title: String
    private let kicker: String?
    private let description: String?
    private let isRoot: Bool
    private let sceneTitle: String?
    private let spoken: String?
    private let saysSync: Bool
    private let wide: Bool
    private let bodyTop: CGFloat
    private let content: Content
    private let actions: Actions
    @Environment(\.layoutMode) private var layout

    /// - Parameters:
    ///   - isRoot: A place's own page; false for a page further in.
    ///   - sceneTitle: What the page calls itself in the app switcher, when its
    ///     title doesn't say where you are.
    ///   - spoken: The title as VoiceOver reads it, on a page further in whose
    ///     name says more than is drawn: "Goal, Run".
    ///   - saysSync: False where the page itself says what the sync words would.
    ///   - wide: Uses the whole width on iPad.
    ///   - bodyTop: The space between the header and the content.
    ///   - actions: Up to two 44-point buttons, right of a place's title.
    init(
        _ title: String, kicker: String? = nil, description: String? = nil, isRoot: Bool = true, sceneTitle: String? = nil,
        spoken: String? = nil, saysSync: Bool = true, wide: Bool = false, bodyTop: CGFloat = Space.s6, @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.kicker = kicker
        self.description = description
        self.isRoot = isRoot
        self.sceneTitle = sceneTitle
        self.spoken = spoken
        self.saysSync = saysSync
        self.wide = wide
        self.bodyTop = bodyTop
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        let page = ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if isRoot {
                    TabRootHeader(title, kicker: kicker, description: description, saysSync: saysSync) { actions }
                } else {
                    SubPageHeader(title, kicker: kicker, description: description, spoken: spoken)
                }
                PageBody(wide: wide) { content }
                    .padding(.top, bodyTop)
                    .padding(.bottom, Space.s10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A row's `.swipeActions` work in it, as they do in a list.
        .swipeActionsContainer()
        .background(layout == .phone ? Palette.page : Palette.canvas)
        if isRoot {
            page.placePage(title, sceneTitle: sceneTitle)
        } else {
            page.subPage(title, sceneTitle: sceneTitle, saysSync: saysSync)
        }
    }
}

/// The top of a place's own page: an optional line over the title, and the
/// page's buttons.
struct TabRootHeader<Actions: View>: View {
    private let title: String
    private let kicker: String?
    private let description: String?
    private let saysSync: Bool
    private let measure: CGFloat?
    private let wrapsActions: Bool
    private let shrinksTitleTo: CGFloat?
    private let actions: Actions
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - measure: On iPad, how wide the page under it goes, so its buttons
    ///     end where that does.
    ///   - wrapsActions: On iPad, they go under a title they don't fit beside:
    ///     a search field and a switch, or a worded button in a narrow window.
    ///   - shrinksTitleTo: The least a phone's title shrinks to, in points at
    ///     the default text size, before it wraps beside the buttons.
    init(_ title: String, kicker: String? = nil, description: String? = nil, saysSync: Bool = true, measure: CGFloat? = nil,
         wrapsActions: Bool = false, shrinksTitleTo: CGFloat? = nil, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title
        self.kicker = kicker
        self.description = description
        self.saysSync = saysSync
        self.measure = measure
        self.wrapsActions = wrapsActions
        self.shrinksTitleTo = shrinksTitleTo
        self.actions = actions()
    }

    var body: some View {
        if layout == .phone {
            // In the page's own column, which a phone's side is wider than.
            PageBody {
                VStack(alignment: .leading, spacing: 0) {
                    row
                    if saysSync { SyncStatusView().padding(.top, Space.s3) }
                }
                .padding(.leading, Space.gutterTitle - Space.gutter)
            }
            .padding(.top, Space.s3)
        } else {
            PageBody { row.frame(maxWidth: measure, alignment: .leading) }.padding(.top, Space.s10)
        }
    }

    private var row: some View {
        // The title's foot meets the buttons' when there is a line over it. At
        // the largest text sizes the buttons go under the title, as wide ones
        // do on iPad where a panel leaves no room beside it.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2))
            : wrapsActions && self.layout == .desktop ? AnyLayout(FlowLayout(spacing: Space.s3, lines: .spread, isOnFoot: kicker != nil))
            : AnyLayout(HStackLayout(alignment: kicker == nil ? .center : .bottom, spacing: Space.s3))
        return layout {
            HeaderWords(title: title, kicker: kicker, description: description,
                        role: self.layout == .phone ? .title : .titleXL,
                        // On a line of its own it has the room.
                        shrinksTo: self.layout == .phone && !textSize.isAccessibilitySize ? shrinksTitleTo : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Space.s2) { actions }
        }
    }
}

/// The top of a page further in, under the system's bar.
struct SubPageHeader: View {
    private let title: String
    private let kicker: String?
    private let description: String?
    private let spoken: String?
    @Environment(\.layoutMode) private var layout

    init(_ title: String, kicker: String? = nil, description: String? = nil, spoken: String? = nil) {
        self.title = title
        self.kicker = kicker
        self.description = description
        self.spoken = spoken
    }

    var body: some View {
        if layout == .phone {
            PageBody { words(.subtitle).padding(.horizontal, Space.gutterTitle - Space.gutter) }.padding(.top, 6)
        } else {
            PageBody { words(.title) }.padding(.top, Space.s2)
        }
    }

    private func words(_ role: TypeRole) -> some View {
        HeaderWords(title: title, kicker: kicker, description: description, role: role, spoken: spoken)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HeaderWords: View {
    let title: String
    let kicker: String?
    let description: String?
    let role: TypeRole
    var shrinksTo: CGFloat?
    /// What VoiceOver reads for the title, where it is more than what is drawn.
    var spoken: String?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let kicker { Text(verbatim: kicker).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim) }
            words.foregroundStyle(Palette.ink)
                .accessibilityLabel(Text(verbatim: spoken ?? title))
                .accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
                .pageTitle()
            if let description {
                Text(verbatim: description).type(.body).foregroundStyle(Palette.dim).padding(.top, 2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The title at the largest size that fits its line, down to the least.
    @ViewBuilder private var words: some View {
        if let shrinksTo {
            let scale = role.size(at: textSize) / role.spec.size
            ViewThatFits(in: .horizontal) {
                ForEach(Array(stride(from: role.spec.size, to: shrinksTo, by: -1)) + [shrinksTo], id: \.self) { size in
                    Text(verbatim: title).type(role, fitted: size * scale).lineLimit(1).fixedSize()
                }
                Text(verbatim: title).type(role, fitted: shrinksTo * scale)
            }
        } else {
            // A group with no name of its own is called by its handle.
            Text(verbatim: HandleBreaks.text(title)).type(role)
        }
    }
}

extension EnvironmentValues {
    /// What Back says on the page after this one, where that isn't its title.
    @Entry var backTitle: String?
}

extension View {
    /// A place's own page: its names, and no navigation bar, whose room for an
    /// iPad window's buttons it leaves for itself. Inside an inspector, which
    /// hands none of it on.
    func placePage(_ title: String, sceneTitle: String? = nil) -> some View {
        navigationTitle(Text(verbatim: title))
            .toolbar(.hidden, for: .navigationBar)
            .startsUnderWindowControls(Space.s3, besideSidebar: true)
            .sceneTitle(sceneTitle ?? title)
    }

    /// A page further in: the system's bar and back button, the title kept for
    /// the page after it, and, on a phone, the sync words at the bar's end.
    ///
    /// - Parameter titleInBar: The page's own title has scrolled away, so the
    ///   bar says it.
    func subPage(_ title: String, sceneTitle: String? = nil, saysSync: Bool = true, titleInBar: Bool = false) -> some View {
        modifier(SubPage(title: title, sceneTitle: sceneTitle ?? title, saysSync: saysSync, titleInBar: titleInBar))
    }
}

private struct SubPage: ViewModifier {
    let title: String
    let sceneTitle: String
    let saysSync: Bool
    let titleInBar: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.backTitle) private var backTitle

    func body(content: Content) -> some View {
        content
            .navigationTitle(Text(verbatim: backTitle ?? title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The page draws its title large; the bar keeps its place empty.
                ToolbarItem(placement: .principal) {
                    if titleInBar {
                        Text(verbatim: title).type(.rowSm).foregroundStyle(Palette.ink).lineLimit(1)
                    } else {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    }
                }
                if saysSync, layout == .phone {
                    ToolbarItem(placement: .topBarTrailing) { SyncStatusView() }.sharedBackgroundVisibility(.hidden)
                }
            }
            .sceneTitle(sceneTitle)
    }
}
