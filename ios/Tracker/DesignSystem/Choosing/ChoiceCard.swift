// A radio or a checkbox inside a light card (docs/ios/port/10-design-system.md
// §9.4; the web's `ChoiceCard.jsx`): the goals, who can see it, the kinds of
// tracker. The chosen one is ringed, and may hold its own settings.

import SwiftUI
import TrackerKit

/// One of a group, or on and off by itself.
nonisolated enum ChoiceType: Sendable {
    case radio, checkbox
}

nonisolated enum ChoiceLayout: Sendable {
    /// Its radio or checkbox, then the words.
    case row
    /// Its icon over the words; a check in the corner when chosen.
    case tile
    /// A tile of a word alone, a row high: a workout's sports.
    case word
    /// Its icon beside the words, across the whole width.
    case wide
}

/// Where a row's radio stands beside its words.
nonisolated enum ChoiceAlignment: Sendable {
    /// Level with the title: for a long description.
    case start
    case center
}

struct ChoiceCard<Settings: View>: View {
    /// Who says whether it is chosen: the caller, or the `ChoiceGroup` round it.
    private enum Source {
        case given(ChoiceType, isOn: Bool, action: () -> Void)
        case group(AnyHashable)
    }

    private let source: Source
    private let layout: ChoiceLayout
    private let title: String
    private let description: String?
    private let badge: String?
    private let lead: LeadMark?
    private let color: TrackerLabel?
    private let picture: AnyView?
    private let outline: Bool
    private let align: ChoiceAlignment
    private let isOff: Bool
    private let settings: Settings

    @State private var changes = 0
    @Environment(\.choiceSet) private var group
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - badge: A word beside the title: "Default".
    ///   - icon: Beside a row's title, over a tile's, before a wide one's.
    ///   - emoji: A tracker's emoji (D-37), drawn in place of `icon` when
    ///     there is one.
    ///   - color: Draws a row's icon on this label's tint: "Your Run tracker".
    ///   - picture: In place of a row's icon, drawn as it is: a badge.
    ///   - outline: No fill, a line round it.
    ///   - settings: What the chosen one sets, under its words.
    init(
        type: ChoiceType = .radio, layout: ChoiceLayout = .row, title: String, description: String? = nil,
        badge: String? = nil, icon: ConceptIcon? = nil, emoji: String? = nil, color: TrackerLabel? = nil,
        picture: AnyView? = nil, outline: Bool = false,
        align: ChoiceAlignment = .start, isOn: Bool, disabled: Bool = false, action: @escaping () -> Void,
        @ViewBuilder settings: () -> Settings = { EmptyView() }
    ) {
        self.init(
            source: .given(type, isOn: isOn, action: action), layout: layout, title: title, description: description,
            badge: badge, lead: LeadMark(emoji: emoji, icon: icon), color: color, picture: picture, outline: outline,
            align: align, isOff: disabled, settings: settings())
    }

    /// One of a `ChoiceGroup(legend:selection:)`, which says whether it is
    /// chosen by this value.
    init(
        value: some Hashable, layout: ChoiceLayout = .row, title: String, description: String? = nil,
        badge: String? = nil, icon: ConceptIcon? = nil, emoji: String? = nil, color: TrackerLabel? = nil,
        picture: AnyView? = nil, outline: Bool = false,
        align: ChoiceAlignment = .start, disabled: Bool = false,
        @ViewBuilder settings: () -> Settings = { EmptyView() }
    ) {
        self.init(
            source: .group(AnyHashable(value)), layout: layout, title: title, description: description, badge: badge,
            lead: LeadMark(emoji: emoji, icon: icon), color: color, picture: picture, outline: outline, align: align,
            isOff: disabled, settings: settings())
    }

    private init(
        source: Source, layout: ChoiceLayout, title: String, description: String?, badge: String?,
        lead: LeadMark?, color: TrackerLabel?, picture: AnyView?, outline: Bool, align: ChoiceAlignment, isOff: Bool,
        settings: Settings
    ) {
        self.source = source
        self.layout = layout
        self.title = title
        self.description = description
        self.badge = badge
        self.lead = lead
        self.color = color
        self.picture = picture
        self.outline = outline
        self.align = align
        self.isOff = isOff
        self.settings = settings
    }

    var body: some View {
        // Settings that turn out empty take no room.
        Group(subviews: Group { if isOn { settings } }) { settings in
            let holds = !settings.isEmpty
            VStack(spacing: 0) {
                head(isWhole: !holds)
                if holds {
                    VStack(alignment: .leading, spacing: 10) { settings }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding([.horizontal, .bottom], Space.s4)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(Text(verbatim: title))
                }
            }
            .modifier(ChoiceSurface(isOn: isOn, outline: outline, isDrawn: holds))
        }
        .haptic(.select, trigger: changes)
    }

    /// The part that is pressed: the whole card, or the words over its
    /// settings.
    @ViewBuilder private func head(isWhole: Bool) -> some View {
        let face = ChoiceFace(
            type: type, layout: layout, title: title, description: description, badge: badge, lead: lead,
            color: color, picture: picture, align: align, isOn: isOn, surface: ChoiceSurface(isOn: isOn, outline: outline, isDrawn: isWhole))
        switch type {
        case .radio:
            Button(action: press) { face }
                .buttonStyle(ChoiceButtonStyle())
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityValue(Text(verbatim: description ?? ""))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .disabled(isOff)
        case .checkbox:
            Toggle(isOn: Binding(get: { isOn }, set: { _ in press() })) { face }
                .toggleStyle(ChoiceToggleStyle())
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityHint(Text(verbatim: description ?? ""))
                .disabled(isOff)
        }
    }

    private func press() {
        switch source {
        case .given(let type, let isOn, let action):
            if type == .checkbox || !isOn { changes += 1 }
            action()
        case .group(let value):
            guard let group else { return }
            if group.type == .checkbox || !isOn { changes += 1 }
            group.press(value)
        }
    }

    private var type: ChoiceType {
        switch source {
        case .given(let type, _, _): type
        case .group: group?.type ?? .radio
        }
    }

    private var isOn: Bool {
        switch source {
        case .given(_, let isOn, _): isOn
        case .group(let value): group?.chosen.contains(value) ?? false
        }
    }

    private var name: String { FieldLabel.name(title, note: badge) }
}

// MARK: - The drawing

/// The card itself: its fill, and its ring, two points of ink when chosen.
private struct ChoiceSurface: ViewModifier {
    let isOn: Bool
    let outline: Bool
    /// `false` where the settings' own card is drawn round it.
    let isDrawn: Bool

    func body(content: Content) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.choice)
        content
            .background(isDrawn && !outline ? Palette.sunken : .clear, in: shape)
            .innerRing(ring.color, width: ring.width, in: shape)
    }

    private var ring: (color: Color, width: CGFloat) {
        if !isDrawn { return (.clear, 0) }
        if isOn { return (Palette.ink, 2) }
        return outline ? (Palette.lineField, 1.5) : (.clear, 0)
    }
}

private struct ChoiceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.isChoicePressed, configuration.isPressed)
    }
}

private struct ChoiceToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { configuration.label }.buttonStyle(ChoiceButtonStyle())
            .speaksAsToggle(configuration)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var isChoicePressed = false
}

private struct ChoiceFace: View {
    let type: ChoiceType
    let layout: ChoiceLayout
    let title: String
    let description: String?
    let badge: String?
    let lead: LeadMark?
    let color: TrackerLabel?
    let picture: AnyView?
    let align: ChoiceAlignment
    let isOn: Bool
    let surface: ChoiceSurface

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isChoicePressed) private var isPressed
    @Environment(\.isInChoiceGrid) private var isInGrid
    @Environment(\.layoutMode) private var layoutMode
    @ScaledMetric(relativeTo: .footnote) private var descriptionLine: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var badgeHeight: CGFloat = 22

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.choice)
        arranged
            .modifier(surface)
            .contentShape(shape)
            .pressState(isPressed, in: shape)
            .foregroundStyle(Palette.ink)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var arranged: some View {
        switch layout {
        case .row:
            HStack(alignment: isCentred ? .center : .top, spacing: Space.s3) {
                mark
                words(gap: 2)
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, Space.s4)
            .frame(
                maxWidth: .infinity, minHeight: description == nil ? Size.rowHMin : Size.choiceRowH,
                alignment: isCentred ? .leading : .topLeading)
        case .tile:
            VStack(alignment: .leading, spacing: 0) {
                if let lead { LeadMarkView(lead, size: 22, fits: true) }
                // At the foot of the least height, and still there in a tile
                // stretched to a taller neighbour's.
                words(gap: 0)
                    .frame(
                        minHeight: Size.choiceTileH - 2 * Space.s3 - (lead == nil ? 0 : 22), alignment: .bottomLeading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .topTrailing) { check.padding(10) }
        case .word:
            words(gap: 0)
                .padding(.vertical, Space.s3)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: Size.rowH, maxHeight: .infinity, alignment: .leading)
                .overlay(alignment: .topTrailing) { check.padding(10) }
        case .wide:
            HStack(spacing: Space.s3) {
                if let lead { LeadMarkView(lead, size: 22, fits: true) }
                words(gap: 2)
            }
            .padding(EdgeInsets(top: Space.s2, leading: Space.s4, bottom: Space.s2, trailing: Size.target))
            .frame(maxWidth: .infinity, minHeight: Size.rowH, alignment: .leading)
            .overlay(alignment: .trailing) { check.padding(.trailing, 14) }
        }
    }

    /// A row with a title and nothing under it is as tall as the title needs,
    /// the mark and the title centred: `choiceRowH` is a title's and a
    /// description's height, and would keep the description's room empty
    /// under the title.
    private var isCentred: Bool { align == .center || description == nil }

    @ViewBuilder private var mark: some View {
        switch type {
        case .radio: RadioMark(isOn: isOn)
        case .checkbox: CheckboxMark(isOn: isOn)
        }
    }

    @ViewBuilder private var check: some View {
        if isOn { CheckDisc(size: 22, check: 12) }
    }

    private func words(gap: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: gap) {
            FlowLayout(spacing: Space.s2) {
                HStack(spacing: Space.s2) {
                    if layout == .row { titleIcon }
                    Text(verbatim: title).type(.row, weight: .heavy)
                }
                if let badge { pill(badge) }
            }
            .foregroundStyle(isEnabled ? Palette.ink : Palette.dim)
            if let description {
                Text(verbatim: description)
                    .type(.caption)
                    .foregroundStyle(isEnabled && isOn ? Palette.ink2 : Palette.dim)
                    // In a grid of tiles the titles of a row line up.
                    .frame(
                        minHeight: layout == .tile && isInGrid && layoutMode == .desktop ? 2 * descriptionLine : nil,
                        alignment: .top)
            }
        }
        .frame(maxWidth: layout == .tile ? nil : .infinity, alignment: .leading)
    }

    @ViewBuilder private var titleIcon: some View {
        if let picture {
            picture
        } else if let lead {
            if let color {
                // The tracker's tint under its emoji (D-37).
                LeadMarkView(lead, size: 13, scales: false)
                    .frame(width: 22, height: 22)
                    .foregroundStyle(color.palette.ink)
                    .background(color.palette.tint, in: .rounded(Radius.choiceSwatch))
            } else {
                LeadMarkView(lead, relativeTo: .callout)
            }
        }
    }

    private func pill(_ words: String) -> some View {
        Text(verbatim: words)
            .type(.micro)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.s2)
            .frame(minHeight: badgeHeight)
            .background(Palette.fill3, in: .capsule)
    }
}

/// A ring, or a filled dot inside one.
struct RadioMark: View {
    let isOn: Bool
    @ScaledMetric(relativeTo: .callout) private var size: CGFloat = Size.checkbox

    var body: some View {
        Circle().fill(Palette.surface)
            .innerRing(isOn ? Palette.ink : Palette.faint, width: isOn ? size * 7 / 22 : 2, in: .circle)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The check that marks a chosen tile or chip, on a disc of ink.
struct CheckDisc: View {
    let size: CGFloat
    let check: CGFloat

    var body: some View {
        ConceptIconView(.check, size: check, weight: .black, scales: false)
            .foregroundStyle(Palette.onInk)
            .frame(width: size, height: size)
            .background(Palette.ink, in: .circle)
            .accessibilityHidden(true)
    }
}

#Preview("ChoiceCard") {
    @Previewable @State var goal = "reach"
    @Previewable @State var remind = true
    ScrollView {
        VStack(spacing: Space.s2) {
            ChoiceCard(title: "No goal", description: "Just keep a record", align: .center, isOn: goal == "none") {
                goal = "none"
            }
            ChoiceCard(
                title: "Reach an amount", description: "20 km a week, in total", align: .center, isOn: goal == "reach",
                action: { goal = "reach" }
            ) {
                Text(verbatim: "Its settings").type(.body)
            }
            ChoiceCard(
                title: "Your Run tracker", description: "It’s public and uses km, so it qualifies.", badge: "Default",
                emoji: "🏃", color: .mustard, isOn: false, action: {})
            ChoiceCard(title: "Not yet", description: "Nothing to count it with.", isOn: false, disabled: true) {}
            ChoiceCard(
                type: .checkbox, title: "Remind me at 20:30", description: "Needs notifications on this device.",
                isOn: remind
            ) { remind.toggle() }
            HStack(spacing: 10) {
                ChoiceCard(layout: .tile, title: "Yes or no", description: "Meditated", icon: .yesNo, isOn: false) {}
                ChoiceCard(layout: .tile, title: "An amount", description: "Km run, kg", icon: .amount, isOn: true) {}
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                ChoiceCard(layout: .word, title: "Run", isOn: true) {}
                ChoiceCard(layout: .word, title: "Ride", isOn: false) {}
            }
            ChoiceCard(
                layout: .wide, title: "From another app", description: "Logs itself from Bluesky posts", icon: .plug,
                outline: true, isOn: false
            ) {}
        }
        .padding()
    }
    .background(Palette.page)
}
