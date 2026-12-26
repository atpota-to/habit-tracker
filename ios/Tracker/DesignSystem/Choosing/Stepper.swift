// A small amount in a form: a figure between a minus and a plus
// (docs/ios/port/10-design-system.md §9.4; the web's `Stepper.jsx`): "20 km".

import SwiftUI
import TrackerKit

/// What the nudges sit on.
nonisolated enum StepperSurface: Sendable {
    /// Inside a chosen `ChoiceCard`: white, with a field's line.
    case sunken
    /// The quiet fill.
    case page
}

struct ConceptStepper: View {
    @Binding private var value: Double
    private let model: StepperModel
    private let unit: String?
    private let label: String
    private let lessLabel: String?
    private let moreLabel: String?
    private let surface: StepperSurface

    /// What is being typed; `nil` until something is.
    @State private var typed: String?
    @State private var choices = 0
    @State private var selection: TextSelection?
    @FocusState private var isTyping: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .largeTitle) private var digit: CGFloat = 26

    /// - Parameters:
    ///   - step: What a nudge adds or takes.
    ///   - decimals: The places the value keeps, and is typed and read at; the
    ///     step's own unless said. Given, a typed value is never moved to the
    ///     step's grid.
    ///   - range: From 0 up unless said. An infinite end is no end.
    ///   - label: Its name: "Goal in km".
    ///   - lessLabel: The minus's name, "1 km less" unless said.
    ///   - format: Another way to print the figure; grouped ("1,250"), it is
    ///     shown so until the field has focus, and typed over as a plain one.
    init(
        value: Binding<Double>, step: Double = 1, decimals: Int? = nil, range: ClosedRange<Double>? = nil,
        unit: String? = nil, label: String, lessLabel: String? = nil, moreLabel: String? = nil,
        format: ((Double) -> String)? = nil, surface: StepperSurface = .sunken
    ) {
        _value = value
        model = StepperModel(step: step, decimals: decimals, range: range, format: format)
        self.unit = unit
        self.label = label
        self.lessLabel = lessLabel
        self.moreLabel = moreLabel
        self.surface = surface
    }

    var body: some View {
        HStack(spacing: Space.s2) {
            nudge(.minus, lessLabel ?? A11yText.lessLabel(step: model.stepText(locale: locale), unit: unit), by: -1)
                .disabled(model.isAtLeast(value))
            figure.frame(maxWidth: .infinity)
            nudge(.plus, moreLabel ?? A11yText.moreLabel(step: model.stepText(locale: locale), unit: unit), by: 1)
                .disabled(model.isAtMost(value))
        }
        .haptic(.select, trigger: choices)
    }

    private func nudge(_ icon: ConceptIcon, _ name: String, by steps: Double) -> some View {
        Button { move(by: steps) } label: { Text(verbatim: name) }
            .buttonStyle(StepperNudgeStyle(icon: icon, surface: surface))
            .buttonRepeatBehavior(.enabled)
            .accessibilityLabel(Text(verbatim: name))
    }

    // MARK: The figure

    private var figure: some View {
        // At the largest text the unit goes under the figure, which needs the
        // width between the nudges to itself.
        let arrangement = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return arrangement {
            field
            if let unit {
                Text(verbatim: unit).type(.row).foregroundStyle(Palette.dim).accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .onTapGesture { isTyping = true }
    }

    private var field: some View {
        // As wide as its words: the same words, unseen, hold the room.
        Text(verbatim: shown.isEmpty ? " " : shown)
            .type(.stepper)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, digit * 0.3)
            .frame(minWidth: digit * 2, minHeight: Size.target)
            .hidden()
            .overlay {
                TextField(text: text, selection: $selection, prompt: FieldPrompt.text("")) { Text(verbatim: label) }
                    .type(.stepper)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Palette.ink)
                    .numberKeyboard(places: model.places(typingOver: value))
                    .focused($isTyping)
                    .submitLabel(.done)
                    .onSubmit(commit)
                    // Return keeps the figure; it never submits the form it is in.
                    .submitScope()
                    .onKeyPress(keys: StepperKey.keys, action: press)
                    .accessibilityLabel(Text(verbatim: label))
                    .accessibilityValue(Text(verbatim: spoken))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: move(by: 1)
                        case .decrement: move(by: -1)
                        @unknown default: break
                        }
                    }
            }
            .onChange(of: typed) { _, new in
                // The field shows what it was given until its text changes back.
                guard let new else { return }
                if let clean = TypedNumber.cleaned(new, locale: locale, places: model.places(typingOver: value)) { typed = clean }
            }
            .onChange(of: isTyping) { _, isTyping in
                if isTyping { selectAll() } else { commit() }
            }
    }

    private var shown: String { typed ?? (isTyping ? model.plain(value) : model.text(value, locale: locale)) }

    private var spoken: String {
        typed ?? A11yText.amountText(value: model.text(value, locale: locale), unit: unit)
    }

    private var text: Binding<String> {
        Binding(get: { shown }, set: { new in if new != shown { typed = new } })
    }

    /// A press on the figure is a wish for another one.
    private func selectAll() {
        let words = shown
        Task { @MainActor in
            guard isTyping, typed == nil else { return }
            selection = TextSelection(range: words.startIndex..<words.endIndex)
        }
    }

    // MARK: Changes

    private func press(_ key: KeyPress) -> KeyPress.Result {
        guard key.modifiers.isDisjoint(with: [.command, .control, .option, .shift]) else { return .ignored }
        if key.key == .escape {
            guard typed != nil else { return .ignored }
            typed = nil
            return .handled
        }
        guard let new = model.value(for: key.key, from: value) else { return .ignored }
        typed = nil
        set(new)
        return .handled
    }

    /// Keeps what was typed, if it is a number.
    private func commit() {
        if let new = model.committed(typed, over: value, locale: locale) { set(new) }
        typed = nil
    }

    private func move(by steps: Double) {
        let from = model.committed(typed, over: value, locale: locale) ?? value
        typed = nil
        set(model.rounded(from + steps * model.step))
    }

    private func set(_ new: Double) {
        guard new != value else { return }
        choices += 1
        value = new
    }
}

/// The keys the figure takes itself; every other goes to the field.
nonisolated enum StepperKey {
    static let keys: Set<KeyEquivalent> = [.upArrow, .downArrow, .pageUp, .pageDown, .home, .end, .escape]
}

/// What a `ConceptStepper` does with a number: TrackerKit's `StepValue`, with
/// this one's step and limits.
nonisolated struct StepperModel {
    var step: Double
    var decimals: Int?
    var lower: Double?
    var upper: Double?
    var format: ((Double) -> String)?

    init(step: Double, decimals: Int?, range: ClosedRange<Double>?, format: ((Double) -> String)? = nil) {
        self.step = step
        self.decimals = decimals
        lower = range.map(\.lowerBound) ?? 0
        upper = range?.upperBound
        if lower?.isFinite == false { lower = nil }
        if upper?.isFinite == false { upper = nil }
        self.format = format
    }

    var places: Int { decimals ?? StepValue.decimals(ofStep: step) }

    func stepText(locale: Locale) -> String {
        StepValue.stepText(step: step, decimals: decimals, locale: locale) { text($0, locale: locale) }
    }

    /// The figure as the reader writes it.
    func text(_ value: Double, locale: Locale) -> String {
        format?(value) ?? StepValue.text(value, step: step, decimals: decimals, locale: locale)
    }

    /// What is typed over: a plain figure at the places it reads at (one with
    /// a `format` and no `decimals` prints up to three).
    func plain(_ value: Double) -> String {
        format == nil ? StepValue.plain(value, step: step, decimals: decimals) : TypedNumber.plain(value, places: decimals ?? 3)
    }

    /// The places the field was filled with, and is read back at.
    func places(typingOver value: Double) -> Int {
        max(places, plain(value).split(separator: ".").dropFirst().first?.count ?? 0)
    }

    func rounded(_ value: Double) -> Double {
        StepValue.round(value, toStep: step, decimals: decimals, min: lower, max: upper)
    }

    /// The value the words typed over `value` ask for, read as `locale` writes
    /// numbers; `nil` when they aren't one.
    func committed(_ typed: String?, over value: Double, locale: Locale) -> Double? {
        typed.flatMap { StepValue.typed($0, locale: locale, places: places(typingOver: value)) }.map(rounded)
    }

    /// Where a key leads. `nil` for another key, and for Home or End where that
    /// end isn't set.
    func value(for key: KeyEquivalent, from value: Double) -> Double? {
        switch key {
        case .upArrow: rounded(value + step)
        case .downArrow: rounded(value - step)
        case .pageUp: rounded(value + step * 10)
        case .pageDown: rounded(value - step * 10)
        case .home: lower.map(rounded)
        case .end: upper.map(rounded)
        default: nil
        }
    }

    func isAtLeast(_ value: Double) -> Bool { lower.map { value <= $0 } ?? false }
    func isAtMost(_ value: Double) -> Bool { upper.map { value >= $0 } ?? false }
}

private struct StepperNudgeStyle: ButtonStyle {
    let icon: ConceptIcon
    let surface: StepperSurface

    func makeBody(configuration: Configuration) -> some View {
        StepperNudgeDrawing(icon: icon, surface: surface, isPressed: configuration.isPressed)
    }
}

private struct StepperNudgeDrawing: View {
    let icon: ConceptIcon
    let surface: StepperSurface
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ConceptIconView(icon, size: 18, scales: false)
            .frame(width: Size.stepperNudge, height: Size.stepperNudge)
            .background(surface == .sunken ? Palette.surface : Palette.fill, in: .circle)
            .innerRing(surface == .sunken ? Palette.lineField : .clear, in: .circle)
            .contentShape(.circle)
            .pressState(isPressed, in: .circle)
            .foregroundStyle(Palette.ink)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

#Preview("ConceptStepper") {
    @Previewable @State var goal = 5.5
    @Previewable @State var cups = 3.0
    VStack(spacing: Space.s4) {
        ConceptStepper(value: $goal, step: 0.5, range: 0.5...50, unit: "km", label: "Weekly goal in km")
            .padding()
            .background(Palette.sunken, in: .rounded(Radius.choice))
        ConceptStepper(value: $cups, range: 0...3, unit: "cups", label: "Coffee limit", surface: .page)
    }
    .padding()
    .background(Palette.page)
}
