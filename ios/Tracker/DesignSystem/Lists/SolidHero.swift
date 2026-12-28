// The top of a tracker's or a challenge's page, in its colour (docs/ios/port/
// 10-design-system.md §9.6; the web's `SolidHero.jsx`), and the panel its body
// sits in.
//
//     VStack(spacing: 0) {
//         SolidHero(color: .brick, back: BackTarget(label: "Trackers", target: …), emoji: "🏃", title: "Run",
//                   figureLabel: "This week", value: "14.1", unit: "of 20 km",
//                   progress: (value: 14.1, max: 20, mark: nil), note: "5.9 km to go this week.") { … }
//         SolidPanel { … }
//     }
//
// The band carries the way back and the page's buttons, so the page hides the
// navigation bar. A status bar over a solid follows it: `.toolbarColorScheme`
// dark for every colour but mustard.

import SwiftUI
import TrackerKit

/// Beside a big figure, two lines at its foot: "47.6 km" over "4.4 km to 2nd".
nonisolated struct SolidHeroAside: Hashable, Sendable {
    var strong: String
    var text: String?

    init(strong: String, text: String? = nil) {
        self.strong = strong
        self.text = text
    }
}

/// How large a phone's title and figure are; on iPad they are one size.
nonisolated enum SolidHeroSize: Sendable {
    /// 28 on 32, over a 56 figure.
    case tracker
    /// 34 on 38, over a 64 one: a challenge's name and your place in it.
    case challenge

    /// The figure's size and line on a phone.
    var figure: (size: CGFloat, line: Double) { self == .tracker ? (56, 60) : (64, 60) }
}

struct SolidHero<Actions: View>: View {
    private let color: TrackerLabel?
    private let back: BackTarget?
    private let eyebrow: String?
    private let eyebrowIcon: ConceptIcon?
    private let mark: LeadMark?
    private let title: String
    private let headingLevel: Int
    private let size: SolidHeroSize
    private let description: String?
    private let figureLabel: String?
    private let value: String?
    private let unit: String?
    private let aside: SolidHeroAside?
    private let loading: String?
    private let progress: (value: Double, max: Double, mark: Double?)?
    private let note: String?
    private let actions: Actions

    /// - Parameters:
    ///   - color: The tracker's; `nil` takes the one around it.
    ///   - emoji: The tracker's emoji, on a white circle beside the title
    ///     (D-37); drawn in place of `icon` when there is one.
    ///   - eyebrow: A line over the title, where it isn't a tracker of yours:
    ///     "Public challenge · 6 people".
    ///   - unit: After the figure, on its line: "of 20 km".
    ///   - aside: In place of a unit, two lines at the figure's foot.
    ///   - loading: The figure and its aside are still being read: their shapes
    ///     hold the place, and VoiceOver hears this.
    ///   - progress: The figure as a bar. `mark` is a share of it, where the
    ///     pace toward a goal's date stands today.
    ///   - backActions: At the end of the way back's line: Edit, share, more.
    init(
        color: TrackerLabel? = nil, back: BackTarget? = nil, eyebrow: String? = nil, eyebrowIcon: ConceptIcon? = nil,
        icon: ConceptIcon? = nil, emoji: String? = nil, title: String, headingLevel: Int = 1, size: SolidHeroSize = .tracker,
        description: String? = nil, figureLabel: String? = nil, value: String? = nil, unit: String? = nil,
        aside: SolidHeroAside? = nil, loading: String? = nil,
        progress: (value: Double, max: Double, mark: Double?)? = nil, note: String? = nil,
        @ViewBuilder backActions: () -> Actions = { EmptyView() }
    ) {
        self.color = color
        self.back = back
        self.eyebrow = eyebrow
        self.eyebrowIcon = eyebrowIcon
        mark = LeadMark(emoji: emoji, icon: icon)
        self.title = title
        self.headingLevel = headingLevel
        self.size = size
        self.description = description
        self.figureLabel = figureLabel
        self.value = value
        self.unit = unit
        self.aside = aside
        self.loading = loading
        self.progress = progress
        self.note = note
        actions = backActions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if back != nil || Actions.self != EmptyView.self { backRow }
            if let eyebrow {
                SolidHeroEyebrow(text: eyebrow, icon: eyebrowIcon).padding(.top, Space.s3)
            }
            SolidHeroTitle(title: title, mark: mark, headingLevel: headingLevel, size: size)
                .padding(.top, eyebrow == nil ? 10 : Space.s1)
            if let description {
                Text(verbatim: description).type(.body, weight: .semibold).padding(.top, Space.s1)
            }
            if let loading {
                SolidHeroShape(label: loading, size: size).padding(.top, 28)
            } else if value != nil || figureLabel != nil {
                SolidHeroFigure(label: figureLabel, value: value, unit: unit, aside: aside, size: size)
                    .padding(.top, aside == nil ? 18 : 28)
            }
            if let progress {
                // The figure over it says the same.
                ProgressBar(value: progress.value, max: progress.max, tone: .onSolid, mark: progress.mark)
                    .padding(.top, Space.s2)
            }
            if let note { Text(verbatim: note).type(.body, weight: .semibold).padding(.top, 10) }
        }
        .modifier(SolidBand())
        .surfaceTone(.solid)
        .trackerLabel(color)
    }

    private var backRow: some View {
        BackBar(back: back, linkInset: 14 - Space.s2, spacing: 2) { actions }
            .frame(minHeight: Size.target)
            .padding(.leading, -14)
            .padding(.trailing, -Space.s2)
    }
}

extension EnvironmentValues {
    /// How far a phone's solid, and the panel over it, go on past their words
    /// to the screen's edges.
    @Entry var solidBleed = EdgeInsets()
}

/// The solid itself: under the status bar on a phone, a rounded card on iPad.
private struct SolidBand: ViewModifier {
    /// How far the solid goes on over a phone's band: under the status bar and
    /// behind a page pulled down. A scroll view's content has no safe area of
    /// its own to ignore, so the band is the first thing on its page.
    private static let above: CGFloat = 1000

    @Environment(\.trackerLabel) private var label
    @Environment(\.layoutMode) private var layout
    @Environment(\.solidBleed) private var bleed

    func body(content: Content) -> some View {
        let l = label.palette
        let words = content.foregroundStyle(l.onSolid).frame(maxWidth: .infinity, alignment: .leading)
        if layout == .phone {
            words
                .padding(EdgeInsets(top: Space.s2, leading: Space.gutterTitle, bottom: 44, trailing: Space.s5))
                .background { l.solid.padding(.top, -Self.above).padding(.leading, -bleed.leading).padding(.trailing, -bleed.trailing) }
        } else {
            let shape: RoundedRectangle = .rounded(Radius.heroDesk)
            words
                .padding(EdgeInsets(top: 22, leading: Space.s8, bottom: 28, trailing: Space.s8))
                .background(l.solid, in: shape)
        }
    }
}

private struct SolidHeroEyebrow: View {
    let text: String
    let icon: ConceptIcon?

    var body: some View {
        HStack(spacing: 6) {
            if let icon { ConceptIconView(icon, size: 14, relativeTo: .footnote) }
            Text(verbatim: text).type(.caption, weight: .bold)
        }
    }
}

private struct SolidHeroTitle: View {
    let title: String
    let mark: LeadMark?
    let headingLevel: Int
    let size: SolidHeroSize
    @Environment(\.trackerLabel) private var label
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(spacing: Space.s3) {
            if let mark {
                // White under the tracker's emoji (D-37), as on a check-in
                // card: on the solid, an emoji of its own hue would be lost.
                LeadMarkView(mark, size: 24, scales: false)
                    .frame(width: Size.target, height: Size.target)
                    .foregroundStyle(label.palette.onWhite)
                    .background(Palette.white, in: .circle)
            }
            words
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .heading(headingLevel)
        }
    }

    @ViewBuilder private var words: some View {
        switch (layout, size) {
        case (.phone, .tracker): Text(verbatim: title).type(.subtitle)
        case (.phone, .challenge): Text(verbatim: title).type(.title, line: 38)
        // 30 on 36.
        default: Text(verbatim: title).type(.subtitle, fitted: TypeRole.subtitle.size(at: textSize) * 30 / 28, line: 36)
        }
    }
}

/// "This week, 14.1 of 20 km": one element, however it is drawn.
private struct SolidHeroFigure: View {
    let label: String?
    let value: String?
    let unit: String?
    let aside: SolidHeroAside?
    let size: SolidHeroSize
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label { Text(verbatim: label).type(.secondary, weight: .bold) }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: aside == nil ? .firstTextBaseline : .bottom, spacing: aside == nil ? Space.s2 : 14) { parts }
                VStack(alignment: .leading, spacing: Space.s1) { parts }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    @ViewBuilder private var parts: some View {
        if let value {
            if layout == .phone {
                Text(verbatim: value)
                    .type(.solidHeroValue, fitted: TypeRole.solidHeroValue.size(at: textSize) * size.figure.size / 56, line: size.figure.line)
            } else {
                Text(verbatim: value).type(.heroXL)
            }
        }
        if let unit { Text(verbatim: unit).type(.buttonSm, weight: .bold, face: .text) }
        if let aside {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: aside.strong).type(.cardName, weight: .heavy)
                if let text = aside.text { Text(verbatim: text).type(.secondary) }
            }
            .padding(.bottom, Space.s1)
        }
    }

    private var spoken: String {
        SolidHeroWords.figure(label: label, value: value, unit: unit, aside: aside)
    }
}

/// The figure and its aside before they are read, as tall as they will be.
private struct SolidHeroShape: View {
    let label: String
    let size: SolidHeroSize
    @Environment(\.layoutMode) private var layout

    var body: some View {
        LoadingRegion(label: label) {
            HStack(alignment: .bottom, spacing: 14) {
                SkeletonBlock(width: 96, height: layout == .phone ? size.figure.line : 62, radius: 12)
                VStack(alignment: .leading, spacing: Space.s2) {
                    SkeletonBlock(width: 72, height: 16)
                    SkeletonBlock(width: 112, height: 12)
                }
                .padding(.bottom, Space.s1)
            }
        }
    }
}

nonisolated enum SolidHeroWords {
    /// The figure as VoiceOver reads it.
    static func figure(label: String?, value: String?, unit: String?, aside: SolidHeroAside?) -> String {
        let figure = [value, unit].compactMap { $0 }.joined(separator: " ")
        return [label, figure, aside?.strong, aside?.text].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The page's body under a `SolidHero`: on a phone a panel in the page's colour
/// rising over the band, on iPad the page itself.
struct SolidPanel<Content: View>: View {
    private let content: Content
    @Environment(\.layoutMode) private var layout
    @Environment(\.solidBleed) private var bleed

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        let isPhone = layout == .phone
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Palette.ink)
            .padding(.top, isPhone ? 22 : Space.s6)
            .padding(.horizontal, isPhone ? Space.gutter : 0)
            .background {
                if isPhone {
                    UnevenRoundedRectangle(
                        topLeadingRadius: Radius.sheet, topTrailingRadius: Radius.sheet, style: .continuous
                    ).fill(Palette.page).padding(.leading, -bleed.leading).padding(.trailing, -bleed.trailing)
                }
            }
            .padding(.top, isPhone ? -24 : 0)
    }
}

#Preview("SolidHero") {
    VStack(spacing: 0) {
        SolidHero(
            color: .brick, back: BackTarget(label: "Trackers", target: .perform {}), emoji: "🏃", title: "Run",
            figureLabel: DesignStrings.thisWeek, value: "14.1", unit: "of 20 km",
            progress: (value: 14.1, max: 20, mark: 0.8), note: "5.9 km to go this week."
        ) {
            Button("Edit") {}.buttonStyle(.concept(.text, size: .sm))
            IconButton(label: "Share", icon: .share, variant: .bare) {}
        }
        SolidPanel { SectionHead(title: "October") }
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Palette.page)
}

#Preview("SolidHero, a challenge, dark") {
    VStack(spacing: 0) {
        SolidHero(
            color: .plum, back: BackTarget(label: "Groups and challenges", target: .perform {}),
            eyebrow: "Public challenge · 6 people", eyebrowIcon: .globe, title: "Autumn kilometres", size: .challenge,
            description: "Most km in October. Ends Saturday 31 October.", value: "3rd",
            aside: SolidHeroAside(strong: "47.6 km", text: "4.4 km to 2nd"))
        SolidPanel { SectionHead(title: "Standings") }
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Palette.page)
    .preferredColorScheme(.dark)
}

#Preview("SolidHero, large text") {
    ScrollView {
        SolidHero(
            color: .mustard, back: BackTarget(label: "Trackers", target: .perform {}), emoji: "📖", title: "Reading",
            figureLabel: DesignStrings.thisWeek, value: "14.1", unit: "of 20 hours",
            progress: (value: 14.1, max: 20, mark: nil), note: "5.9 hours to go this week.")
    }
    .background(Palette.page)
    .dynamicTypeSize(.accessibility2)
}
