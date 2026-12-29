// A row in a list, 50 to 64 points high (docs/ios/port/10-design-system.md
// §9.6; the web's `ListRow.jsx`): a setting, a challenge, what was logged
// today. `ConceptList` draws the rules between rows.
//
//     ConceptList(label: "Settings") {
//         ListRow(title: "Check-ins", value: "3", target: .perform { … })
//         ListRow(title: "Autumn kilometres", subtitle: "Most km in October",
//                 value: ListRowValue(strong: "3rd", " of 6"), target: …) {
//             RowIcon(icon: .trophy, color: .brick)
//         }
//     }

import SwiftUI
import TrackerKit

/// What a row says at its end: "Off", or "**3rd** of 6".
nonisolated struct ListRowValue: Hashable, Sendable, ExpressibleByStringLiteral {
    /// The part that counts, in ink; what follows it is dim.
    var strong: String?
    var text: String

    init(strong: String? = nil, _ text: String = "") {
        self.strong = strong
        self.text = text
    }

    init(stringLiteral value: String) { self.init(value) }

    /// The words as they are read.
    var words: String { (strong ?? "") + text }
}

nonisolated enum ListRowSize: Sendable, CaseIterable {
    /// 64 with a subtitle, 50 without.
    case auto
    case sm, md
    /// 64, and on a card 60 with its title as large as a page row's: "12
    /// badges" under your level.
    case lg

    func minHeight(hasSubtitle: Bool) -> CGFloat {
        switch self {
        case .auto: hasSubtitle ? Size.rowH : Size.rowHMin
        case .sm: Size.rowHMin
        case .md: 56
        case .lg: Size.rowH
        }
    }
}

nonisolated enum ListRowVariant: Sendable, CaseIterable {
    case plain
    /// On its own, with a line round it: "3 people checked in today".
    case card
}

nonisolated enum ListRowDensity: Sendable, CaseIterable {
    case standard
    /// To `TrackerRow`'s measure, for a row among them: an area's challenges.
    /// Lead it with a `RowIcon` of 36.
    case tracker
    /// A setting: a line under the title makes it no heavier, and VoiceOver
    /// hears the line after the value, as the row's hint.
    case setting
}

struct ListRow<Leading: View, Subtitle: View, Value: View, Trailing: View>: View {
    private let title: String
    /// What VoiceOver reads after the title.
    private var a11yValue: String
    private var a11yHint: String
    private let hasSubtitle: Bool
    /// Whether the subtitle and the value are the caller's drawings.
    private let isDrawn: Bool
    private let chevron: Bool
    private let target: ActionTarget?
    private let size: ListRowSize
    private let current: Bool
    private let variant: ListRowVariant
    private let density: ListRowDensity
    private let leading: Leading
    private let subtitle: Subtitle
    private let value: Value
    private let trailing: Trailing
    /// After the title, on its line while there is room.
    private var badge: AnyView?
    /// What the title is read as, where that is more than it says.
    private var spokenTitle: String?
    /// VoiceOver calls it a link, not a button.
    private var isLink = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // At the largest text sizes the control goes under the words.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Space.s2))
        layout {
            main
            trailing.padding(textSize.isAccessibilitySize ? EdgeInsets(top: 0, leading: 6, bottom: 10, trailing: 0) : EdgeInsets())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .innerRing(variant == .card ? Palette.line : .clear, width: 1.5, in: .rounded(Radius.button))
    }

    /// The row but for its trailing control: one element for VoiceOver.
    @ViewBuilder private var main: some View {
        if let target {
            ActionLink(target: target) { words }
                .buttonStyle(ListRowStyle(face: face))
                .accessibilityLabel(Text(verbatim: spokenTitle ?? title))
                .accessibilityValue(Text(verbatim: a11yValue))
                .accessibilityHint(Text(verbatim: a11yHint))
                .accessibilityAddTraits(current ? .isSelected : [])
                .accessibilityRemoveTraits(isLink ? .isButton : [])
                .accessibilityAddTraits(isLink ? .isLink : [])
                // Voice Control is told what the row shows.
                .accessibilityInputLabels(spokenTitle.map { [Text(verbatim: title), Text(verbatim: $0)] } ?? [Text(verbatim: title)])
        } else {
            ListRowFace(style: face, isInteractive: false, isPressed: false) { words }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spokenTitle ?? title))
                .accessibilityValue(Text(verbatim: a11yValue))
                .accessibilityHint(Text(verbatim: a11yHint))
                .accessibilityAddTraits(current ? .isSelected : [])
        }
    }

    private var face: ListRowFaceStyle {
        ListRowFaceStyle(
            minHeight: density == .tracker ? Size.trackerRowH
                : isTallCard ? 60
                : variant == .card ? 56 : size.minHeight(hasSubtitle: hasSubtitle),
            padding: density == .tracker ? EdgeInsets(top: 7, leading: 6, bottom: 7, trailing: 6)
                : EdgeInsets(top: 0, leading: variant == .card ? 14 : 6, bottom: 0, trailing: variant == .card ? 14 : 6),
            radius: variant == .card ? Radius.button : Radius.segment,
            isCurrent: current, fills: isTallCard)
    }

    private var isTallCard: Bool { variant == .card && size == .lg }

    private var words: some View {
        let stacks = textSize.isAccessibilitySize
        return RowLayout(gap: Space.s3) {
            if !stacks { leading }
            VStack(alignment: .leading, spacing: 1) {
                // Over the words, which then have the row's whole width.
                if stacks { leading.padding(.bottom, Space.s1) }
                BadgedTitle(badge: badge) {
                    Text(verbatim: HandleBreaks.text(title))
                        .type(titleRole, weight: titleWeight)
                        .foregroundStyle(Palette.ink)
                }
                subtitle.modifier(DrawnSlot(isDrawn: isDrawn, role: .caption, weight: .medium))
                // And the value, with no width beside the title, goes under it.
                if stacks { valueInItsType }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, density == .tracker ? 0 : 6)
            .layoutValue(key: RowPart.self, value: .words)
            if !stacks {
                if Value.self != EmptyView.self {
                    Text(verbatim: BalancedLines.stacked(HandleBreaks.parts(title))).type(titleRole, weight: titleWeight).rowMeasure()
                }
                valueInItsType.multilineTextAlignment(.trailing).layoutValue(key: RowPart.self, value: .value)
            }
            if chevron {
                ConceptIconView(.chevronRight, size: 16, relativeTo: .callout)
                    .foregroundStyle(Palette.iconDim)
                    .padding(.leading, -2)
            }
        }
    }

    private var valueInItsType: some View {
        value.modifier(DrawnSlot(isDrawn: isDrawn, role: .rowSm, weight: .semibold))
    }

    private var titleRole: TypeRole { variant == .card && !isTallCard ? .rowSm : .row }

    private var titleWeight: ConceptWeight {
        if isTallCard { return .bold }
        if variant == .card { return .semibold }
        return hasSubtitle && density == .standard ? .heavy : .bold
    }
}

extension ListRow where Subtitle == ListRowSubtitle, Value == ListRowValueText {
    /// - Parameters:
    ///   - value: At the row's end; at most 55% of its width, and it wraps.
    ///   - chevron: On by default for a row that leads somewhere and has no
    ///     control of its own.
    ///   - target: Where the row leads; `nil` for one that only says something.
    ///   - current: The one open beside the list (the tracker in the inspector).
    ///   - leading: A `RowIcon`, an `Avatar`.
    ///   - trailing: A control beside the row, never inside it: Follow.
    init(
        title: String, subtitle: String? = nil, value: ListRowValue? = nil, chevron: Bool? = nil,
        target: ActionTarget? = nil, size: ListRowSize = .auto, current: Bool = false, variant: ListRowVariant = .plain,
        density: ListRowDensity = .standard, @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        // A hint is what a press is about, so a row that does nothing has none.
        let isHint = density == .setting && target != nil
        a11yValue = [isHint ? nil : subtitle, value?.words].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        a11yHint = isHint ? subtitle ?? "" : ""
        hasSubtitle = !(subtitle ?? "").isEmpty
        isDrawn = false
        self.chevron = chevron ?? (target != nil && Trailing.self == EmptyView.self)
        self.target = target
        self.size = size
        self.current = current
        self.variant = variant
        self.density = density
        self.leading = leading()
        self.subtitle = ListRowSubtitle(text: subtitle)
        self.value = ListRowValueText(value: value)
        self.trailing = trailing()
    }
}

extension ListRow {
    /// A row whose subtitle and value are drawn: lines, a bar, stars.
    ///
    /// - Parameters:
    ///   - a11yValue: What the row reads after its title: the words drawn, as
    ///     the caller composes them. The drawings themselves are not read.
    ///   - subtitle: Under the title, in the subtitle's own type; an
    ///     `EmptyView` for a row with none.
    ///   - value: At the row's end; nothing drawn takes no room.
    init(
        title: String, a11yValue: String, chevron: Bool? = nil, target: ActionTarget? = nil, size: ListRowSize = .auto,
        current: Bool = false, variant: ListRowVariant = .plain, density: ListRowDensity = .standard,
        @ViewBuilder leading: () -> Leading, @ViewBuilder subtitle: () -> Subtitle,
        @ViewBuilder value: () -> Value = { EmptyView() }, @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.a11yValue = a11yValue
        a11yHint = ""
        hasSubtitle = Subtitle.self != EmptyView.self
        isDrawn = true
        self.chevron = chevron ?? (target != nil && Trailing.self == EmptyView.self)
        self.target = target
        self.size = size
        self.current = current
        self.variant = variant
        self.density = density
        self.leading = leading()
        self.subtitle = subtitle()
        self.value = value()
        self.trailing = trailing()
    }
}

extension ListRow {
    /// The same row with a badge after its title, a supporter's, and the words
    /// the title is read as: "1st, Mira Okafor · Supporter". When those say the
    /// rest of the row too, it is `whole`, and nothing is read after them.
    func titled(_ spoken: String, whole: Bool = false, badge: AnyView? = nil) -> Self {
        var row = self
        row.spokenTitle = spoken
        if whole { row.a11yValue = "" }
        row.badge = badge
        return row
    }

    /// The same row, read with its place in a list that can be put in order,
    /// before what else it says: "2 of 5".
    func placed(_ place: String) -> Self {
        var row = self
        row.a11yValue = [place, a11yValue].filter { !$0.isEmpty }.joined(separator: ", ")
        return row
    }

    /// The same row, with why a press does nothing yet: "This needs a
    /// connection." An empty one leaves the row its own.
    func hinted(_ words: String) -> Self {
        var row = self
        if !words.isEmpty { row.a11yHint = words }
        return row
    }

    /// The same row, leading out of the app: a web page. A trait on the row
    /// from outside would be an element of its own, with no name.
    func link(_ isLink: Bool = true) -> Self {
        var row = self
        row.isLink = isLink
        return row
    }
}

/// A title, and what follows it.
private struct BadgedTitle<Title: View>: View {
    let badge: AnyView?
    @ViewBuilder let title: Title

    var body: some View {
        if let badge {
            FlowLayout(spacing: 6, lineSpacing: 2) {
                title
                badge
            }
        } else {
            title
        }
    }
}

/// The type a drawn subtitle or value inherits, so a `Text` in one reads as the
/// row's own. VoiceOver reads the row's `a11yValue` instead.
private struct DrawnSlot: ViewModifier {
    let isDrawn: Bool
    let role: TypeRole
    let weight: ConceptWeight

    func body(content: Content) -> some View {
        if isDrawn {
            content.setsOwnType().type(role, weight: weight).foregroundStyle(Palette.dim).accessibilityHidden(true)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            content
        }
    }
}

/// A row's subtitle, when it is words.
struct ListRowSubtitle: View {
    let text: String?

    var body: some View {
        if let text, !text.isEmpty {
            Text(verbatim: HandleBreaks.text(text)).type(.caption).foregroundStyle(Palette.dim)
        }
    }
}

/// A row's value, when it is words.
struct ListRowValueText: View {
    let value: ListRowValue?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let value, !value.words.isEmpty {
            // At the largest text one word wider than the row would break
            // inside: "Recommende" and "d". It shrinks to fit.
            let shrinks = textSize.isAccessibilitySize && !value.words.contains(" ")
            Text("\(strong(value))\(Text(verbatim: value.text))")
                .type(.rowSm, weight: .semibold)
                .foregroundStyle(Palette.dim)
                .lineLimit(shrinks ? 1 : nil)
                .minimumScaleFactor(shrinks ? 0.6 : 1)
        }
    }

    private func strong(_ value: ListRowValue) -> Text {
        Text(verbatim: value.strong ?? "")
            .font(TypeRole.rowSm.font(weight: .heavy))
            .foregroundStyle(Palette.ink)
    }
}

/// A handle too long for its line breaks before one of its dots, not inside a
/// name. Only the drawn text has the breaks; VoiceOver reads the handle. The
/// word joiner keeps "y." from being kerned across the break, which leaves the
/// line's box too narrow and cuts its last letter.
nonisolated enum HandleBreaks {
    static func text(_ words: String) -> String {
        words.hasPrefix("@") ? words.replacing(".", with: "\u{200B}\u{2060}.") : words
    }

    /// The same for a handle among other words: "By @jonas.bsky.social".
    static func within(_ sentence: String) -> String {
        sentence.components(separatedBy: " ").map(text).joined(separator: " ")
    }

    /// The words with a space at each of those breaks: what no line can part.
    static func parts(_ words: String) -> String { words.hasPrefix("@") ? words.replacing(".", with: " .") : words }
}

// MARK: - The row's box

/// How the pressable part of a row is drawn.
nonisolated struct ListRowFaceStyle {
    var minHeight: CGFloat
    var padding: EdgeInsets
    var radius: CGFloat
    var isCurrent: Bool
    /// As tall as the room it is given: a card beside a taller one.
    var fills = false
}

private struct ListRowStyle: ButtonStyle {
    let face: ListRowFaceStyle

    func makeBody(configuration: Configuration) -> some View {
        ListRowFace(style: face, isInteractive: true, isPressed: configuration.isPressed) { configuration.label }
    }
}

/// The rounded block a row lights up as, under a pointer, with the keyboard's
/// focus or as the current one.
struct ListRowFace<Content: View>: View {
    let style: ListRowFaceStyle
    let isInteractive: Bool
    let isPressed: Bool
    @ViewBuilder let content: Content
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let shape: RoundedRectangle = .rounded(style.radius)
        let isUnderPointer = isInteractive && isEnabled && isHovered
        content
            .padding(style.padding)
            .frame(maxWidth: .infinity, minHeight: style.minHeight, maxHeight: style.fills ? .infinity : nil, alignment: .leading)
            .background(style.isCurrent ? Palette.fillOn : isUnderPointer ? Palette.sunken : .clear, in: shape)
            .contentShape(shape)
            .pressState(isPressed, in: shape, hover: .own)
            .foregroundStyle(Palette.ink)
            .animation(Motion.quick, value: isUnderPointer)
            .onHover { isHovered = $0 }
            .litRow(style.isCurrent || isUnderPointer || isInteractive && (isFocused || isPressed))
    }
}

// MARK: - The list

/// Rows with a rule between them. The rules either side of a lit row give way,
/// so its rounded corners never meet a straight line. A list longer than a few
/// screens keeps only the rows near the one in front (`LongPage`).
struct ConceptList<Rows: View>: View {
    private let label: String?
    private let rules: Bool
    private let rows: Rows
    @State private var lit: Set<Subview.ID> = []

    /// - Parameters:
    ///   - label: What it holds, unless a heading beside it says so.
    ///   - rules: False for rows that keep apart by themselves.
    init(label: String? = nil, rules: Bool = true, @ViewBuilder rows: () -> Rows) {
        self.label = label
        self.rules = rules
        self.rows = rows()
    }

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: rows) { rows in
                if rows.count > LongPage.over { LazyVStack(spacing: 0) { ruled(rows) } } else { ruled(rows) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label ?? ""))
    }

    private func ruled(_ rows: SubviewsCollection) -> some View {
        let ids = rows.map(\.id), next = Dictionary(zip(ids, ids.dropFirst())) { first, _ in first }
        return ForEach(rows) { row in
            row
                .onPreferenceChange(LitRow.self) { isLit in
                    if isLit { lit.insert(row.id) } else if lit.contains(row.id) { lit.remove(row.id) }
                }
                .overlay(alignment: .bottom) {
                    if rules, let next = next[row.id] { rule(isShown: !lit.contains(row.id) && !lit.contains(next)) }
                }
        }
    }

    private func rule(isShown: Bool) -> some View {
        Rectangle().fill(Palette.rule).frame(height: 1).offset(y: 1)
            .opacity(isShown ? 1 : 0)
            .animation(Motion.quick, value: isShown)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Whether a row is drawn as a lit block, for the list round it.
nonisolated struct LitRow: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Tells a `ConceptList` this row stands out as a block, so it draws no rule
    /// against it.
    func litRow(_ isLit: Bool) -> some View { preference(key: LitRow.self, value: isLit) }
}

#Preview("ListRow") {
    ScrollView {
        VStack(spacing: Space.s6) {
            ConceptList(label: "Settings") {
                ListRow(title: "Check-ins", value: "3", target: .perform {})
                ListRow(title: "Pause check-ins", value: "Off", target: .perform {}, current: true)
                ListRow(title: "Blocked accounts", value: "2", target: .perform {})
            }
            ConceptList(label: "Groups and challenges") {
                ListRow(
                    title: "Autumn kilometres", subtitle: "Most km in October · 13 days left",
                    value: ListRowValue(strong: "3rd", " of 6"), target: .perform {}
                ) { RowIcon(icon: .trophy, color: .brick) }
                ListRow(title: "Priya Nair", subtitle: "Tracks climbing, sleep") {
                    Avatar(name: "Priya Nair", size: .s36)
                } trailing: {
                    Button("Follow") {}.buttonStyle(.concept(.secondary, size: .sm))
                }
            }
            ListRow(title: "3 people checked in today", target: .perform {}, variant: .card) {
                AvatarStack(names: ["Mira Okafor", "Jonas Berg", "Sam Lee"])
            }
        }
        .padding(Space.gutter)
    }
    .background(Palette.page)
}

#Preview("ListRow, dark, large text") {
    ConceptList(label: "Groups and challenges") {
        ListRow(
            title: "Autumn kilometres", subtitle: "Most km in October · 13 days left",
            value: ListRowValue(strong: "3rd", " of 6"), target: .perform {}
        ) { RowIcon(icon: .trophy, color: .brick) }
        ListRow(title: "Pause check-ins", value: "Off", target: .perform {})
    }
    .padding(Space.gutter)
    .background(Palette.page)
    .dynamicTypeSize(.accessibility2)
    .preferredColorScheme(.dark)
}
