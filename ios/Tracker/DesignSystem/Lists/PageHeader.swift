// The top of a page and its one title (docs/ios/port/10-design-system.md §9.6;
// the web's `PageHeader.jsx`). Two shapes: a place's own page, with up to two
// buttons beside its title, and a page further in, whose way back and buttons
// stand on a line over a smaller one.
//
//     PageHeader(title: "Friends") { IconButton(label: "Find people", icon: .search) { … } }
//     PageHeader(title: "Mira Okafor", back: BackTarget(label: "Friends", target: …)) { … }
//
// A page in the shell takes its header from `ScreenScaffold`, whose back button
// is the system's; this is for one with no system bar.

import SwiftUI
import TrackerKit

struct PageHeader<Actions: View>: View {
    private let title: String
    private let kicker: String?
    private let description: String?
    private let headingLevel: Int
    private let isSubPage: Bool
    private let back: BackTarget?
    private let flush: Bool
    private let actions: Actions
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    /// A place's own page.
    ///
    /// - Parameters:
    ///   - kicker: A quieter line over the title: "Sunday 18 October".
    ///   - flush: No gutters of its own, where what it sits in pads.
    ///   - actions: Up to two 44-point buttons.
    init(
        title: String, kicker: String? = nil, description: String? = nil, headingLevel: Int = 1, flush: Bool = false,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.kicker = kicker
        self.description = description
        self.headingLevel = headingLevel
        isSubPage = false
        back = nil
        self.flush = flush
        self.actions = actions()
    }

    /// A page further in.
    ///
    /// - Parameters:
    ///   - back: The way up; `nil` where the system's bar has it, which leaves
    ///     the title alone.
    ///   - backActions: The page's own buttons, at the end of the way back's
    ///     line.
    init(
        title: String, back: BackTarget?, kicker: String? = nil, description: String? = nil, headingLevel: Int = 1,
        flush: Bool = false, @ViewBuilder backActions: () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.kicker = kicker
        self.description = description
        self.headingLevel = headingLevel
        isSubPage = true
        self.back = back
        self.flush = flush
        actions = backActions()
    }

    var body: some View {
        if isSubPage { subPage } else { place }
    }

    private var isPhone: Bool { layout == .phone }
    /// The gutters are the header's own on a phone; elsewhere the page pads.
    private var hasGutters: Bool { isPhone && !flush }

    private var place: some View {
        // The title's foot meets the buttons' when there is a line over it. At
        // the largest text sizes the buttons go under the title.
        let row = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2))
            : AnyLayout(HStackLayout(alignment: kicker == nil ? .center : .bottom, spacing: Space.s3))
        return row {
            words(isPhone ? .title : .titleXL)
            HStack(spacing: Space.s2) { actions }
        }
        .foregroundStyle(Palette.ink)
        .padding(.top, isPhone ? Space.s3 : 0)
        .padding(.leading, hasGutters ? Space.gutterTitle : 0)
        .padding(.trailing, hasGutters ? Space.gutter : 0)
    }

    private var subPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let back {
                BackBar(back: back, linkInset: hasGutters ? Space.gutterTitle - 2 * Space.s2 : 0, spacing: Space.s2) { actions }
                .frame(minHeight: Size.target)
                // Its chevron starts where the title does.
                .padding(.leading, hasGutters ? Space.s2 : -Space.s2)
                .padding(.trailing, hasGutters ? Space.s3 : 0)
            }
            words(isPhone ? .subtitle : .title)
                .padding(.top, isPhone ? 6 : Space.s2)
                .padding(.horizontal, hasGutters ? Space.gutterTitle : 0)
        }
        .foregroundStyle(Palette.ink)
        .padding(.top, isPhone ? Space.s2 : 0)
    }

    private func words(_ role: TypeRole) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let kicker { Text(verbatim: kicker).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim) }
            Text(verbatim: title).type(role).foregroundStyle(Palette.ink).heading(headingLevel)
            if let description {
                Text(verbatim: HandleBreaks.text(description)).type(.body, weight: .medium).foregroundStyle(Palette.dim).padding(.top, 2)
                    .accessibilityLabel(Text(verbatim: description))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("PageHeader") {
    VStack(alignment: .leading, spacing: Space.s8) {
        PageHeader(title: "Friends") {
            IconButton(label: "Find people", icon: .search) {}
            IconButton(label: "Invite", icon: .invite) {}
        }
        PageHeader(title: "Good evening", kicker: "Sunday 18 October") {
            IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
        }
        PageHeader(
            title: "Mira Okafor", back: BackTarget(label: "Friends", target: .perform {}), description: "@mira.bsky.social"
        ) { IconButton(label: "More", icon: .dots, variant: .bare) {} }
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Palette.page)
}

#Preview("PageHeader, iPad") {
    PageHeader(title: "Groups and challenges", back: BackTarget(label: "Friends", target: .perform {}))
        .padding(Space.s10)
        .background(Palette.canvas)
        .environment(\.layoutMode, .desktop)
}

#Preview("PageHeader, dark, large text") {
    PageHeader(title: "Good evening", kicker: "Sunday 18 October") {
        IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
    }
    .background(Palette.page)
    .dynamicTypeSize(.accessibility2)
    .preferredColorScheme(.dark)
}
