// Five answers, each a number and its word (docs/ios/port/10-design-system.md
// §9.11; the web's `RatingInput.jsx`; D2, DD2). A tap logs the answer and the
// screen moves on, so there is no button after it.

import SwiftUI
import TrackerKit

extension [RatingOption] {
    /// 1 to 5, "Awful" to "Great".
    static var `default`: [RatingOption] {
        DesignStrings.ratingWords.enumerated().map { RatingOption(value: $0 + 1, label: $1) }
    }
}

struct RatingInput: View {
    private let options: [RatingOption]
    private let value: Int?
    private let label: String
    private let surface: InputSurface
    private let layout: LayoutMode?
    private let digitKeys: Bool
    private let onChange: (Int) -> Void

    @Environment(\.layoutMode) private var screenLayout
    @Environment(\.dynamicTypeSize) private var textSize
    @FocusState private var isFocused: Bool
    /// Where a hardware keyboard's arrows have moved, not yet an answer.
    @State private var cursor: Int?
    @State private var width: CGFloat = .infinity
    @State private var taps = 0

    /// - Parameters:
    ///   - value: The answer already logged, `nil` for none.
    ///   - label: The question.
    ///   - digitKeys: Lets a digit answer while the group has the keyboard.
    ///   - onChange: Called with every press, the logged answer's own too.
    init(
        options: [RatingOption] = .default, value: Int?, label: String, surface: InputSurface = .card,
        layout: LayoutMode? = nil, digitKeys: Bool = true, onChange: @escaping (Int) -> Void
    ) {
        self.options = options
        self.value = value
        self.label = label
        self.surface = surface
        self.layout = layout
        self.digitKeys = digitKeys
        self.onChange = onChange
    }

    private var isPad: Bool { (layout ?? screenLayout) == .desktop }

    var body: some View {
        // In a narrow column five answers keep 44 points each, and a phone's type.
        let isLarge = isPad && width > 360
        BoardLayout(
            columns: .exactly(textSize.isAccessibilitySize ? 1 : options.count), gap: isPad ? min(10, width * 0.03) : Space.s2
        ) {
            ForEach(Array(options.enumerated()), id: \.element.value) { index, option in
                RatingAnswer(
                    option: option, state: state(index), surface: surface, corner: isPad ? Radius.choice : Radius.button,
                    inset: isPad ? 14 : 12, isLarge: isLarge
                ) { log(index) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .focusable()
        .focused($isFocused)
        .onKeyPress(phases: .down) { press(key: $0) }
        .onChange(of: isFocused) { if !isFocused { cursor = nil } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
        .haptic(.select, trigger: taps)
    }

    private func state(_ index: Int) -> RatingAnswer.State {
        options[index].value == value ? .logged : cursor == index ? .cursor : .plain
    }

    private func log(_ index: Int) {
        cursor = nil
        taps += 1
        onChange(options[index].value)
    }

    private func press(key press: KeyPress) -> KeyPress.Result {
        let logged = options.firstIndex { $0.value == value }
        switch RatingKeys.action(
            for: press.key, modifiers: press.modifiers, from: cursor ?? logged, values: options.map(\.value), digits: digitKeys
        ) {
        case .move(let index): cursor = index
        case .log(let index): log(index)
        case nil: return .ignored
        }
        return .handled
    }
}

/// What a hardware keyboard does to a rating: arrows only move, so looking
/// along the answers never logs one.
nonisolated enum RatingKeys {
    enum Action: Equatable, Sendable { case move(Int), log(Int) }

    /// - Parameter current: The answer the keyboard is on: where the arrows
    ///   moved, else the logged one, else none.
    static func action(
        for key: KeyEquivalent, modifiers: EventModifiers = [], from current: Int?, values: [Int], digits: Bool
    ) -> Action? {
        // Arrow keys carry `.numericPad` of their own.
        guard !values.isEmpty, modifiers.isDisjoint(with: [.command, .control, .option]) else { return nil }
        let start = current ?? 0
        switch key {
        case .rightArrow, .downArrow: return .move((start + 1) % values.count)
        case .leftArrow, .upArrow: return .move((start - 1 + values.count) % values.count)
        case .home: return .move(0)
        case .end: return .move(values.count - 1)
        case .space, .return: return .log(start)
        default:
            guard digits, let index = values.firstIndex(where: { String($0) == String(key.character) }) else { return nil }
            return .log(index)
        }
    }
}

private struct RatingAnswer: View {
    enum State { case plain, cursor, logged }

    let option: RatingOption
    let state: State
    let surface: InputSurface
    let corner: CGFloat
    let inset: CGFloat
    let isLarge: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Button(action: action) {
            if textSize.isAccessibilitySize {
                HStack(spacing: Space.s4) {
                    number
                    word
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Space.s5)
                .frame(maxWidth: .infinity, minHeight: Size.startButton)
            } else {
                VStack(spacing: 0) {
                    number
                    Spacer(minLength: Space.s1)
                    word.multilineTextAlignment(.center)
                }
                .padding(.vertical, inset)
                .frame(maxWidth: .infinity)
                .frame(height: surface == .card ? Size.ratingAnswer : Size.ratingAnswerPage)
            }
        }
        .buttonStyle(AnswerTileStyle(state: tile, surface: surface, corner: corner))
        .accessibilityLabel(Text(verbatim: A11yText.ratingAnswerLabel(value: option.value, word: option.label)))
        .accessibilityAddTraits(state == .logged ? .isSelected : [])
    }

    private var tile: AnswerTileStyle.State {
        switch state {
        case .plain: .plain
        case .cursor: .cursor
        case .logged: .logged
        }
    }

    private var number: some View {
        Text(verbatim: String(option.value)).type(isLarge ? .ratingNumberPad : .ratingNumber).lineLimit(1)
    }

    /// A long word of someone's own shrinks before it breaks.
    private var word: some View {
        Text(verbatim: option.label).type(isLarge ? .row : .secondary, weight: isLarge ? .heavy : .bold)
            .lineLimit(textSize.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 2)
    }
}

/// An answer that is a tile of its own: glass on a card, the tint on a page,
/// and the logged one the brightest there is.
struct AnswerTileStyle: ButtonStyle {
    enum State { case plain, cursor, logged }

    let state: State
    let surface: InputSurface
    let corner: CGFloat
    @Environment(\.trackerLabel) private var label

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(corner)
        let face = configuration.label.background(fill, in: shape)
        Group {
            if state == .logged, surface == .page { face.solidRing(in: shape) } else { face }
        }
        .contentShape(shape)
        .pressState(configuration.isPressed, in: shape)
        .foregroundStyle(ink)
        .animation(Motion.quick, value: state)
    }

    private var fill: Color {
        let l = label.palette
        return switch (state, surface) {
        case (.plain, .card): l.glass
        case (.cursor, .card): .cssMix(l.onSolid, 0.14, l.glass)
        case (.logged, .card): Palette.white
        case (.plain, .page): l.tint
        case (.cursor, .page): .cssMix(l.tint, 0.9, l.ink)
        case (.logged, .page): l.solid
        }
    }

    private var ink: Color {
        let l = label.palette
        return switch (state, surface) {
        case (.logged, .card): l.onWhite
        case (_, .card), (.logged, .page): l.onSolid
        case (_, .page): l.ink
        }
    }
}

#Preview("RatingInput") {
    @Previewable @State var mood: Int? = 4
    VStack(spacing: 0) {
        RatingInput(value: mood, label: "How was today, overall?") { mood = $0 }
            .padding()
            .background(TrackerLabel.plum.palette.solid)
        RatingInput(value: mood, label: "How was today, overall?", surface: .page) { mood = $0 }.padding()
    }
    .trackerLabel(.plum)
}

#Preview("RatingInput, dark, large text") {
    RatingInput(value: 2, label: "How was today, overall?") { _ in }
        .padding()
        .background(TrackerLabel.plum.palette.solid)
        .trackerLabel(.plum)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}
