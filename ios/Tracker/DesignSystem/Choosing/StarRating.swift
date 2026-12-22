// Five stars in halves (docs/ios/port/10-design-system.md §9.4; the web's
// `StarRating.jsx`): a book's or a film's rating, kept as 1 to 10. A press on a
// star's leading half gives the half; one on the rating shown takes it away.

import SwiftUI
import TrackerKit

/// A star in a 24-point box, the web's own path: an outline and a fill that
/// keep their two colours, as a symbol's would not.
nonisolated struct StarShape: Shape {
    static let points: [CGPoint] = [
        (12, 2.6), (14.83, 8.67), (21.47, 9.41), (16.52, 13.91), (17.9, 20.46), (12, 17.1), (6.1, 20.46), (7.48, 13.91),
        (2.53, 9.41), (9.17, 8.67),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        var path = Path()
        path.addLines(Self.points.map { CGPoint(x: rect.minX + $0.x * scale, y: rect.minY + $0.y * scale) })
        path.closeSubpath()
        return path
    }
}

struct StarRating: View {
    enum Size: Sendable {
        /// Five targets.
        case md
        /// A row's figure, read only.
        case sm
    }

    private let value: Int
    private let onChange: ((Int?) -> Void)?
    private let label: String
    private let size: Size
    private let readOnly: Bool
    private let color: TrackerLabel?
    private let disabled: Bool

    @State private var preview: Int?
    @State private var changes = 0
    @FocusState private var isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - value: Half stars, 1 to 10; `nil` or 0 is none.
    ///   - onChange: Called with another rating, `nil` when it is taken away.
    ///   - label: Its name, the words over it: "Your stars".
    ///   - color: The stars' label, that of the tracker round it unless said.
    init(
        value: Int?, onChange: ((Int?) -> Void)? = nil, label: String = DesignStrings.stars, size: Size = .md,
        readOnly: Bool = false, color: TrackerLabel? = nil, disabled: Bool = false
    ) {
        self.value = StarSteps.clamp(value.map(Double.init))
        self.onChange = onChange
        self.label = label
        self.size = size
        self.readOnly = readOnly
        self.color = color
        self.disabled = disabled
    }

    var body: some View {
        if readOnly {
            stars(value)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: A11yText.starText(value)))
                .accessibilityAddTraits(.isImage)
        } else {
            control
        }
    }

    private var isOff: Bool { disabled || !isEnabled }

    private var control: some View {
        stars(preview ?? value)
            .contentShape(.rect)
            .contentShape(.hoverEffect, .rounded(Radius.field))
            .focusable(!isOff)
            .focused($isFocused)
            .onKeyPress(phases: [.down, .repeat]) { press in
                guard let key = StarKey(press) else { return .ignored }
                apply(StarSteps.next(value, key: key))
                return .handled
            }
            .onTapGesture(coordinateSpace: .local) { location in
                guard !isOff, let picked = star(at: location.x) else { return }
                preview = nil
                isFocused = true
                apply(StarSteps.afterPress(value, picked: picked))
            }
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let location) where !isOff: preview = star(at: location.x)
                default: preview = nil
                }
            }
            .opacity(isOff ? 0.5 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(verbatim: A11yText.starText(value)))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: apply(StarSteps.next(value, key: .increment))
                case .decrement: apply(StarSteps.next(value, key: .decrement))
                @unknown default: break
                }
            }
            // A double tap would otherwise press the middle of the row. With
            // nothing for it to do, this isn't a button either.
            .accessibilityAction {}
            .accessibilityRemoveTraits(.isButton)
            .disabled(isOff)
            .haptic(.select, trigger: changes)
    }

    private func stars(_ shown: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(StarSteps.fills(shown).enumerated()), id: \.offset) { _, fill in
                Star(fill: fill, side: side).padding(padding)
            }
        }
        .trackerLabel(color)
    }

    private func star(at x: CGFloat) -> Int? { StarSteps.press(x: x, width: 5 * (side + 2 * padding)) }

    private func apply(_ change: StarChange) {
        guard !isOff, case .set(let new) = change else { return }
        changes += 1
        onChange?(new)
    }

    // `Size` in here is the stars' own.
    private var side: CGFloat { size == .md ? DesignMetrics.Size.star : DesignMetrics.Size.starSmall }
    private var padding: CGFloat { size == .md ? DesignMetrics.Size.starPad : DesignMetrics.Size.starPadSmall }
}

private struct Star: View {
    let fill: StarFill
    let side: CGFloat
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let line = StrokeStyle(lineWidth: 1.6 * side / 24, lineJoin: .round)
        ZStack {
            if fill != .whole { StarShape().stroke(Palette.lineField, style: line) }
            if fill != .empty {
                StarShape().fill(label.palette.mark)
                    .overlay { StarShape().stroke(label.palette.mark, style: line) }
                    .mask(alignment: .leading) { Rectangle().frame(width: fill == .half ? side / 2 : side) }
            }
        }
        .frame(width: side, height: side)
    }
}

extension StarKey {
    /// The key that was pressed, if a rating takes it. One held with Option,
    /// Control or Command is somebody else's.
    nonisolated init?(_ press: KeyPress) {
        guard press.modifiers.isDisjoint(with: [.option, .control, .command]) else { return nil }
        self.init(press.key)
    }

    nonisolated init?(_ key: KeyEquivalent) {
        switch key {
        case .rightArrow, .upArrow: self = .increment
        case .leftArrow, .downArrow: self = .decrement
        case .pageUp: self = .pageUp
        case .pageDown: self = .pageDown
        case .home: self = .home
        case .end: self = .end
        // Forward delete arrives as U+007F, which `.deleteForward` isn't.
        case .delete, .deleteForward, "\u{7F}", "0": self = .clear
        default:
            guard let digit = key.character.wholeNumberValue, (1...5).contains(digit) else { return nil }
            self = .digit(digit)
        }
    }
}

#Preview("StarRating") {
    @Previewable @State var stars: Int? = 7
    VStack(alignment: .leading, spacing: Space.s4) {
        StarRating(value: stars, onChange: { stars = $0 }, label: "Your stars", color: .plum)
        StarRating(value: 9, size: .sm, readOnly: true, color: .kraft)
        StarRating(value: 4, disabled: true)
    }
    .padding()
    .background(Palette.page)
}
