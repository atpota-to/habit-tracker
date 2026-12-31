// What the check-in's inputs share (docs/ios/port/10-design-system.md §9.11):
// the surface they are drawn on, the button that logs, and the dial with a
// nudge at either side of a number.

import SwiftUI
import TrackerKit

/// Where an answer is given.
nonisolated enum InputSurface: Sendable, CaseIterable {
    /// A check-in card, on the tracker's solid.
    case card
    /// A page or a sheet: the log sheet, a tracker's foot.
    case page
}

/// "Log 5.9 km", "Start", "Stop": the one big button of an answer. White on a
/// card, the tracker's solid on a page.
struct AnswerButton: View {
    enum Look { case primary, quiet }

    private let title: String
    private let icon: ConceptIcon?
    private let look: Look
    private let surface: InputSurface
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.trackerLabel) private var label
    @Environment(\.cardRoom) private var room

    /// - Parameter look: `.quiet` is a wash with a ring round it, so that Stop
    ///   never looks like Start.
    init(
        _ title: String, icon: ConceptIcon? = nil, look: Look = .primary, surface: InputSurface = .card,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.look = look
        self.surface = surface
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let icon { ConceptIconView(icon, size: 16, relativeTo: .title3) }
                Text(verbatim: title).type(.button).multilineTextAlignment(.center)
            }
            .padding(.horizontal, Space.s4)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, minHeight: surface == .card && room != .typing ? Size.startButton : Size.buttonH)
        }
        .buttonStyle(AnswerButtonStyle(fill: fill, ink: ink, ring: ring))
    }

    private var fill: Color {
        let l = label.palette
        guard isEnabled else { return surface == .card ? Palette.onSolidWash : Palette.fillOn }
        return switch (look, surface) {
        case (.primary, .card): Palette.white
        case (.primary, .page): l.solid
        case (.quiet, .card): Palette.onSolidWash
        case (.quiet, .page): l.tint
        }
    }

    private var ink: Color {
        let l = label.palette
        guard isEnabled else { return surface == .card ? l.onSolidDim : Palette.dim }
        return switch (look, surface) {
        case (.primary, .card): l.onWhite
        case (.primary, .page), (.quiet, .card): l.onSolid
        case (.quiet, .page): l.ink
        }
    }

    private var ring: AnswerButtonStyle.Ring {
        guard isEnabled else { return .absent }
        return look == .quiet ? .line(ink, width: 2) : surface == .page ? .solid : .absent
    }
}

/// The face of a button that answers: its fill, and the ring that keeps it
/// apart from what it is on.
struct AnswerButtonStyle: ButtonStyle {
    enum Ring: Equatable { case absent, solid, line(Color, width: CGFloat) }

    let fill: Color
    let ink: Color
    let ring: Ring
    var radius: CGFloat = Radius.button

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(radius)
        let face = configuration.label.background(fill, in: shape)
        Group {
            switch ring {
            case .absent: face
            case .solid: face.solidRing(in: shape)
            case .line(let color, let width): face.innerRing(color, width: width, in: shape)
            }
        }
        .contentShape(shape)
        .pressState(configuration.isPressed, in: shape)
        .foregroundStyle(ink)
    }
}

/// A number between two round buttons that move it, its unit under it; beside
/// it where the keyboard leaves no line to spare.
struct NumberDial<Number: View>: View {
    let surface: InputSurface
    /// "km", "glasses of 8".
    let unit: String?
    let lessLabel: String
    let moreLabel: String
    let isAtMin: Bool
    let isAtMax: Bool
    let nudge: (_ up: Bool) -> Void
    @ViewBuilder let number: Number
    @Environment(\.trackerLabel) private var label
    @Environment(\.cardRoom) private var room

    var body: some View {
        HStack(spacing: Space.s2) {
            nudgeButton(lessLabel, .minus, isOff: isAtMin) { nudge(false) }
            let isTyping = room == .typing
            (isTyping ? AnyLayout(HStackLayout(spacing: Space.s2)) : AnyLayout(VStackLayout(spacing: 0))) {
                number
                if let unit {
                    Text(verbatim: unit)
                        .type(surface == .card ? .buttonSm : .row, weight: .bold, face: .text, line: 22)
                        .foregroundStyle(surface == .card ? label.palette.onSolid : Palette.dim)
                        .multilineTextAlignment(.center)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            nudgeButton(moreLabel, .plus, isOff: isAtMax) { nudge(true) }
        }
        .padding(.top, room == .whole ? Space.s2 : 0)
        .padding(.bottom, room == .typing ? 0 : 14)
    }

    private func nudgeButton(_ name: String, _ icon: ConceptIcon, isOff: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ConceptIconView(icon, size: 22, scales: false)
        }
        .buttonStyle(NudgeStyle(surface: surface))
        .disabled(isOff)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityShowsLargeContentViewer {
            ConceptIconView(icon)
            Text(verbatim: name)
        }
    }
}

private struct NudgeStyle: ButtonStyle {
    let surface: InputSurface
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.trackerLabel) private var label

    func makeBody(configuration: Configuration) -> some View {
        let side = surface == .card ? Size.cardNudge : Size.pageNudge
        configuration.label
            .frame(width: side, height: side)
            .background(surface == .card ? Palette.onSolidWash : Palette.fill, in: .circle)
            .contentShape(.circle)
            .pressState(configuration.isPressed, in: .circle, hover: .highlight)
            .foregroundStyle(surface == .card ? label.palette.onSolid : Palette.ink)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

extension InputSurface {
    /// The number of an amount or a count.
    func amountRole(in room: CardRoom) -> TypeRole {
        switch (self, room) {
        case (.card, .whole): .amountCard
        case (.card, .typing): .solidHeroValue
        case (.card, .short), (.page, _): .amountPage
        }
    }

    /// The colour of a number, and of the words under it.
    func ink(_ label: TrackerLabel) -> Color { self == .card ? label.palette.onSolid : Palette.ink }
    func dim(_ label: TrackerLabel) -> Color { self == .card ? label.palette.onSolidDim : Palette.dim }
    /// What a field of a number sits on while it is written in.
    var fieldFill: Color { self == .card ? Palette.onSolidWash : Palette.sunken }
}

#Preview("AnswerButton, NumberDial") {
    ForEach(InputSurface.allCases, id: \.self) { surface in
        VStack(spacing: 10) {
            NumberDial(
                surface: surface, unit: "km", lessLabel: "0.1 km less", moreLabel: "0.1 km more", isAtMin: true,
                isAtMax: false, nudge: { _ in }
            ) { Text(verbatim: "0.0").type(surface == .card ? .amountCard : .amountPage).foregroundStyle(surface.ink(.brick)) }
            AnswerButton("Log 5.9 km", surface: surface) {}
            AnswerButton("Stop", icon: .stop, look: .quiet, surface: surface) {}
            AnswerButton("Log", surface: surface) {}.disabled(true)
        }
        .padding()
        .background(surface == .card ? TrackerLabel.brick.palette.solid : Palette.page)
    }
    .trackerLabel(.brick)
}
