// The one button (docs/ios/port/10-design-system.md §9.3; the web's
// `Button.jsx`), as a style, so a `Button`, a `NavigationLink` or a `ShareLink`
// stays what it is:
//
//     Button("Next") { … }.buttonStyle(.concept(.primary, full: true))
//     Button { … } label: { ButtonLabel("Log 5.9 km") }
//         .buttonStyle(.concept(.label, full: true)).trackerLabel(.brick)
//     Button("Start") { … }.buttonStyle(.concept(.onDark, full: true, iconEnd: .arrowRight))

import SwiftUI
import TrackerKit

nonisolated enum ButtonVariant: Sendable, CaseIterable {
    /// Ink: the one per screen (Next, Join).
    case primary
    /// The quiet fill: Back, Cancel, Invite; the queue chip's on the check-in.
    case secondary
    /// The tracker's solid: "Log Run".
    case label
    /// White on the check-in: Start.
    case onDark
    /// White on a check-in card, its words in the card's colour.
    case onSolid
    /// An outline on a check-in card: "Change it first".
    case onSolidOutline
    /// A secondary on the iPad's canvas, where a fill would be lost.
    case outline
    /// Words alone, in the colour of where they sit: "See all", "Edit".
    case text
}

nonisolated enum ButtonSize: Sendable, CaseIterable {
    /// 56 high: a page's own.
    case lg
    /// 52: an iPad panel's.
    case md
    /// 44: in a header or a row.
    case sm
}

/// - Parameters:
///   - full: As wide as the row allows. A button beside it keeps its natural
///     width.
///   - busy: Its words give way to a spinner, a press does nothing, and
///     VoiceOver reads `busyLabel` ("Saving") after its name.
///   - kbd: A key hint after the words, while a keyboard is connected.
///   - waits: Drawn as a disabled one, but still pressed and read aloud (the
///     web's `aria-disabled`): the action says why it can't yet, or does
///     nothing while an `.accessibilityHint` says it.
struct ConceptButtonStyle: PrimitiveButtonStyle {
    var variant: ButtonVariant
    var size: ButtonSize = .lg
    var full = false
    var pill = false
    var icon: ConceptIcon?
    var iconEnd: ConceptIcon?
    var kbd: String?
    var busy = false
    var busyLabel: String?
    var waits = false

    /// A style can only keep a press from its action by holding the trigger, so
    /// this wraps a button of its own and `ConceptButtonFace` draws it.
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role) {
            if !busy { configuration.trigger() }
        } label: {
            configuration.label
        }
        .buttonStyle(ConceptButtonFace(style: self))
        // Beside a full button in a stack, this one is given its width first.
        .layoutPriority(full ? 0 : 1)
    }
}

extension PrimitiveButtonStyle where Self == ConceptButtonStyle {
    static func concept(
        _ variant: ButtonVariant, size: ButtonSize = .lg, full: Bool = false, pill: Bool = false,
        icon: ConceptIcon? = nil, iconEnd: ConceptIcon? = nil, kbd: String? = nil,
        busy: Bool = false, busyLabel: String? = nil, waits: Bool = false
    ) -> ConceptButtonStyle {
        ConceptButtonStyle(
            variant: variant, size: size, full: full, pill: pill, icon: icon, iconEnd: iconEnd, kbd: kbd,
            busy: busy, busyLabel: busyLabel, waits: waits)
    }
}

/// A button's words, or its words over a quieter line: "First check-in", "4
/// questions, about a minute".
struct ButtonLabel: View {
    private let title: String
    private let sub: String?
    @Environment(\.buttonWords) private var words

    init(_ title: String, sub: String? = nil) {
        self.title = title
        self.sub = sub
    }

    var body: some View {
        if let sub {
            VStack(spacing: 0) {
                Text(verbatim: title).type(.buttonSm, weight: words.weight, face: words.face)
                Text(verbatim: sub).type(.micro, weight: .semibold).opacity(0.82)
            }
            .setsOwnType()
            // 60 high, 8 over and under, with the button's own.
            .padding(.vertical, Space.s2 - ButtonRoom.words)
            .frame(minHeight: 60 - 2 * ButtonRoom.words)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(title), \(sub)"))
        } else {
            Text(verbatim: title)
        }
    }
}

/// The room over and under a button's words, seen where they wrap in larger
/// text: two lines of the web's size leave its button as high as it is.
private nonisolated enum ButtonRoom {
    static let words = Space.s1
    static let smallWords: CGFloat = 2
}

/// How a button sets its words.
nonisolated struct ButtonWords: Equatable, Sendable {
    var role: TypeRole
    var weight: ConceptWeight
    var face: ConceptFace

    init(_ role: TypeRole, _ weight: ConceptWeight, _ face: ConceptFace) {
        self.role = role
        self.weight = weight
        self.face = face
    }

    init(_ variant: ButtonVariant, _ size: ButtonSize) {
        self = switch (variant, size) {
        case (.text, .sm): .init(.secondary, .bold, .text)
        case (.text, _): .init(.rowSm, .bold, .text)
        case (_, .sm): .init(.rowSm, .heavy, .text)
        case (.secondary, _), (.outline, _): .init(.buttonSm, .bold, .display)
        case (.onSolidOutline, .lg): .init(.button, .heavy, .text)
        case (.onSolidOutline, .md): .init(.buttonSm, .heavy, .text)
        case (_, .lg): .init(.button, .heavy, .display)
        case (_, .md): .init(.buttonSm, .heavy, .display)
        }
    }
}

extension EnvironmentValues {
    /// What a two-line label takes from the button round it.
    @Entry fileprivate var buttonWords = ButtonWords(.buttonSm, .heavy, .display)
    /// The quiet fill of a secondary button. On a sunken card, where `fill` all
    /// but vanishes, it is `fill3`.
    @Entry var secondaryFill: Color = Palette.fill
}

// MARK: - The drawing

/// How a `ConceptButtonStyle` looks, for something that takes a `ButtonStyle`
/// and no other (a `Menu` drawn as a button).
struct ConceptButtonFace: ButtonStyle {
    let style: ConceptButtonStyle

    func makeBody(configuration: Configuration) -> some View {
        ButtonDrawing(style: style, label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct ButtonDrawing<Label: View>: View {
    let style: ConceptButtonStyle
    let label: Label
    let isPressed: Bool

    @Environment(\.isEnabled) private var isNotDisabled
    @Environment(\.trackerLabel) private var tracker
    @Environment(\.surfaceTone) private var surface
    @Environment(\.secondaryFill) private var secondaryFill

    private var isEnabled: Bool { isNotDisabled && (style.busy || !style.waits) }

    var body: some View {
        let shape: RoundedRectangle = .rounded(style.pill ? Self.pillRadius : radius)
        let look = look
        words
            .modifier(HiddenWhileBusy(isBusy: style.busy))
            .padding(.leading, padding(besideIcon: style.icon != nil))
            .padding(.trailing, padding(besideIcon: false))
            .padding(.vertical, style.size == .sm ? ButtonRoom.smallWords : ButtonRoom.words)
            .frame(minWidth: Size.target, minHeight: minHeight)
            .frame(maxWidth: style.full ? .infinity : nil)
            .overlay {
                if style.busy {
                    ProgressView().tint(look.ink ?? surface.ink(tracker)).accessibilityHidden(true)
                }
            }
            .background(look.fill, in: shape)
            .innerRing(look.line ?? .clear, width: 1.5, in: shape)
            .modifier(SolidRingIf(isOn: style.variant == .label && isEnabled, shape: shape))
            .contentShape(shape)
            .pressState(isPressed && !style.busy && isEnabled, in: shape)
            .modifier(Foreground(color: look.ink))
            .opacity(look.opacity)
            .accessibilityValue(Text(verbatim: style.busy ? style.busyLabel ?? "" : ""))
    }

    private var words: some View {
        let words = ButtonWords(style.variant, style.size)
        let textStyle = words.role.spec.style ?? .body
        return HStack(spacing: style.iconEnd != nil ? 10 : style.size == .sm ? 6 : Space.s2) {
            if let icon = style.icon { ConceptIconView(icon, size: iconSize, relativeTo: textStyle) }
            label
                .type(words.role, weight: words.weight, face: words.face)
                .multilineTextAlignment(.center)
                .environment(\.buttonWords, words)
            if let iconEnd = style.iconEnd { ConceptIconView(iconEnd, size: iconEndSize, relativeTo: textStyle) }
            if let kbd = style.kbd { KbdHint(kbd).padding(.leading, 2).environment(\.kbdTone, kbdTone) }
        }
    }

    // MARK: Sizes

    private static var pillRadius: CGFloat { 999 }

    private var minHeight: CGFloat {
        if style.variant == .text { return Size.target }
        return switch style.size {
        case .lg: Size.buttonH
        case .md: Size.buttonHPanel
        case .sm: Size.buttonHSmall
        }
    }

    private var radius: CGFloat {
        switch style.size {
        case .lg: Radius.button
        case .md: Radius.pick
        case .sm: Radius.chip
        }
    }

    private func padding(besideIcon: Bool) -> CGFloat {
        if besideIcon, style.size == .sm { return Space.s3 }
        if style.variant == .text { return Space.s2 }
        return switch style.size {
        case .lg: 22
        case .md: Space.s5
        case .sm: Space.s4
        }
    }

    /// The web's callers pass 16 in a small button and 18 in the others.
    private var iconSize: CGFloat { style.size == .sm && style.variant != .text ? 16 : 18 }
    private var iconEndSize: CGFloat { style.size == .sm ? 16 : Size.icon }

    // MARK: Colours

    private struct Look {
        var fill: Color = .clear
        /// `nil` takes the colour of where the button sits.
        var ink: Color?
        var line: Color?
        var opacity = 1.0
    }

    private var look: Look {
        let l = tracker.palette
        return switch style.variant {
        case .primary: isEnabled ? Look(fill: Palette.ink, ink: Palette.onInk) : Look(fill: Palette.fillOn, ink: Palette.dim)
        case .label: isEnabled ? Look(fill: l.solid, ink: l.onSolid) : Look(fill: Palette.fillOn, ink: Palette.dim)
        case .secondary:
            surface == .checkin
                ? Look(fill: Palette.checkinChip, ink: isEnabled ? Palette.checkinInk : Palette.checkinDim)
                : Look(fill: secondaryFill, ink: isEnabled ? Palette.ink : Palette.dim)
        case .outline: Look(fill: Palette.surface, ink: isEnabled ? Palette.ink : Palette.dim, line: Palette.lineField)
        case .onDark:
            isEnabled
                ? Look(fill: Palette.checkinOn, ink: Palette.checkinOnInk)
                : Look(fill: Palette.checkinChip, ink: Palette.checkinDim)
        case .onSolid: Look(fill: Palette.white, ink: l.onWhite, opacity: isEnabled ? 1 : 0.6)
        case .onSolidOutline: Look(ink: l.onSolid, line: l.onSolidLine, opacity: isEnabled ? 1 : 0.6)
        case .text: Look(opacity: isEnabled ? 1 : 0.6)
        }
    }

    private var kbdTone: KbdTone? {
        switch style.variant {
        case .primary: .ink
        case .label: .solid
        default: nil
        }
    }
}

extension SurfaceTone {
    /// The words' colour on this surface, for what can't inherit it (a
    /// spinner's tint).
    nonisolated func ink(_ label: TrackerLabel) -> Color {
        switch self {
        case .page: Palette.ink
        case .checkin: Palette.checkinInk
        case .solid: label.palette.onSolid
        }
    }
}

/// Keeps the words' room and their name while the spinner stands in for them. A
/// view at zero opacity would leave the accessibility tree with its name.
private struct HiddenWhileBusy: ViewModifier {
    let isBusy: Bool

    func body(content: Content) -> some View {
        if isBusy {
            content.mask { Color.clear }
        } else {
            content
        }
    }
}

private struct Foreground: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        if let color { content.foregroundStyle(color) } else { content }
    }
}

private struct SolidRingIf<S: InsettableShape>: ViewModifier {
    let isOn: Bool
    let shape: S

    func body(content: Content) -> some View {
        if isOn { content.solidRing(in: shape) } else { content }
    }
}

#Preview("Buttons") {
    ScrollView {
        VStack(spacing: Space.s3) {
            ForEach([ButtonSize.lg, .md, .sm], id: \.self) { size in
                HStack(spacing: Space.s2) {
                    Button("Back") {}.buttonStyle(.concept(.secondary, size: size))
                    Button("Next") {}.buttonStyle(.concept(.primary, size: size, full: true))
                }
                Button("Log 5.9 km") {}.buttonStyle(.concept(.label, size: size, full: true)).trackerLabel(.mustard)
            }
            Button {} label: { ButtonLabel("First check-in", sub: "4 questions, about a minute") }
                .buttonStyle(.concept(.primary, full: true))
            Button("Create Run") {}.buttonStyle(.concept(.primary, full: true, busy: true, busyLabel: "Saving"))
            Button("Next") {}.buttonStyle(.concept(.primary, full: true)).disabled(true)
        }
        .padding()
    }
    .background(Palette.page)
}

#Preview("Buttons, dark, large text") {
    VStack(spacing: Space.s3) {
        Button("Log Run") {}.buttonStyle(.concept(.label, full: true)).trackerLabel(.brick)
        Button("Edit") {}.buttonStyle(.concept(.secondary, size: .sm, pill: true, icon: .pencil))
        Button("See all") {}.buttonStyle(.concept(.text, size: .sm))
    }
    .padding()
    .background(Palette.page)
    .foregroundStyle(Palette.ink)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility3)
}
