// One big figure you drag or type (docs/ios/port/10-design-system.md §9.11; the
// web's `AmountInput.jsx`; D2b on a card, D4b on a page), with a nudge at either
// side, quick picks under it and "Log 5.9 km".
//
//     AmountInput(value: $km, step: 0.1, decimals: 2, unit: "km", label: "Distance in km") { log($0) }

import SwiftUI
import TrackerKit

struct AmountInput: View {
    @Binding private var value: Double
    private let model: StepperModel
    private let unit: String?
    private let label: String
    private let picks: [PickOption<Double>]
    private let picksLabel: String
    private let logLabel: String?
    private let showLog: Bool
    private let hint: String?
    private let showsHint: Bool
    private let lessLabel: String?
    private let moreLabel: String?
    private let surface: InputSurface
    private let color: TrackerLabel?
    private let dragStep: CGFloat
    private let figureFocus: AccessibilityFocusState<Bool>.Binding?
    private let onLog: ((Double) -> Void)?
    private let onTyping: ((Double?) -> Void)?

    @State private var draft: String?
    @State private var changes = 0

    /// - Parameters:
    ///   - step: What a nudge and eight points of a drag move it by.
    ///   - decimals: The places it keeps and reads at; the step's own unless
    ///     said. Given, a value is never moved to the step's grid: 5.23 typed
    ///     into an amount stepping by 0.1 stays 5.23.
    ///   - range: From 0 up unless said. An infinite end is no end.
    ///   - label: Its name: "Distance in km".
    ///   - picks: "5.9 km", with "reaches 20" under it.
    ///   - logLabel: "Log 5.9 km" unless said.
    ///   - showLog: `false` leaves Log to a sheet's foot.
    ///   - hint: "Drag the number, or tap it to type".
    ///   - showsHint: `false` where the screen draws those words somewhere
    ///     else: under a check-in's card.
    ///   - lessLabel: The minus's name, "0.1 km less" unless said.
    ///   - color: The colour of the picks and Log on a page. On a card they
    ///     take the card's.
    ///   - onLog: What Log does with the figure; `nil` draws no Log.
    ///   - format: Another way to print the figure.
    ///   - figureFocus: The screen's hold on VoiceOver's place, to put it on
    ///     the number when this takes another view's place.
    ///   - onTyping: Told the figure being typed, once it is one, and `nil`
    ///     when it is kept or let go: a sheet's own Log, which a press reaches
    ///     before the field gives up its focus.
    init(
        value: Binding<Double>, step: Double = 1, decimals: Int? = nil, range: ClosedRange<Double>? = nil,
        unit: String? = nil, label: String, picks: [PickOption<Double>] = [], picksLabel: String = DesignStrings.quickPicks,
        logLabel: String? = nil, showLog: Bool = true, hint: String? = nil, showsHint: Bool = true,
        lessLabel: String? = nil, moreLabel: String? = nil, surface: InputSurface = .card,
        color: TrackerLabel? = nil, onLog: ((Double) -> Void)? = nil, format: ((Double) -> String)? = nil,
        dragStep: CGFloat = 8, figureFocus: AccessibilityFocusState<Bool>.Binding? = nil,
        onTyping: ((Double?) -> Void)? = nil
    ) {
        _value = value
        model = StepperModel(step: step, decimals: decimals, range: range, format: format)
        self.unit = unit
        self.label = label
        self.picks = picks
        self.picksLabel = picksLabel
        self.logLabel = logLabel
        self.showLog = showLog
        self.hint = hint
        self.showsHint = showsHint
        self.lessLabel = lessLabel
        self.moreLabel = moreLabel
        self.surface = surface
        self.color = color
        self.dragStep = dragStep
        self.figureFocus = figureFocus
        self.onLog = onLog
        self.onTyping = onTyping
    }

    var body: some View {
        VStack(spacing: 10) {
            NumberDial(
                surface: surface, unit: unit,
                lessLabel: lessLabel ?? A11yText.lessLabel(step: model.stepText, unit: unit),
                moreLabel: moreLabel ?? A11yText.moreLabel(step: model.stepText, unit: unit),
                isAtMin: model.isAtLeast(value), isAtMax: model.isAtMost(value)
            ) { up in
                set(settled() + (up ? model.step : -model.step))
            } number: {
                AmountFigure(
                    value: value, draft: $draft, model: model, unit: unit, label: label, hint: hint, surface: surface,
                    dragStep: dragStep, focus: figureFocus, set: set, keep: { _ = settled() })
            }
            if showsHint, let hint { AmountHint(text: hint, surface: surface) }
            if !picks.isEmpty {
                PickGroup(
                    label: picksLabel, options: picks, selection: draft == nil && picks.contains { $0.value == value } ? value : nil,
                    onChange: { draft = nil; set($0) }, onCard: surface == .card, columns: picks.count)
            }
            if showLog, let onLog {
                AnswerButton(logLabel ?? A11yText.logLabel(value: model.text(shown), unit: unit), surface: surface) {
                    onLog(settled())
                }
            }
        }
        .modifier(InputColor(color: color))
        .haptic(.select, trigger: changes)
        .onChange(of: draft) { onTyping?(model.committed(draft)) }
    }

    /// What Log would log: the figure being typed, once it is one.
    private var shown: Double { model.committed(draft) ?? value }

    /// Keeps what is being typed, and says what the value then is.
    private func settled() -> Double {
        guard draft != nil else { return value }
        let kept = shown
        draft = nil
        set(kept)
        return kept
    }

    private func set(_ new: Double) {
        let new = model.rounded(new)
        guard new != value else { return }
        changes += 1
        value = new
    }
}

/// A label id of the input's own, on a page; without one the card's stands.
struct InputColor: ViewModifier {
    let color: TrackerLabel?

    func body(content: Content) -> some View {
        if let color { content.trackerLabel(color) } else { content }
    }
}

private struct AmountHint: View {
    let text: String
    let surface: InputSurface
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Text(verbatim: text).type(.caption, weight: .semibold)
            .foregroundStyle(surface.dim(label))
            .multilineTextAlignment(.center)
            // The figure's own hint says it.
            .accessibilityHidden(true)
    }
}

// MARK: - The figure

/// The number: dragged sideways, moved by the arrow keys, or, tapped, written
/// in.
private struct AmountFigure: View {
    let value: Double
    @Binding var draft: String?
    let model: StepperModel
    let unit: String?
    let label: String
    let hint: String?
    let surface: InputSurface
    let dragStep: CGFloat
    /// The screen's own hold, where it has one.
    let focus: AccessibilityFocusState<Bool>.Binding?
    let set: (Double) -> Void
    /// Ends the writing, keeping it.
    let keep: () -> Void

    @Environment(\.trackerLabel) private var trackerLabel
    @Environment(\.dynamicTypeSize) private var textSize
    @FocusState private var isFocused: Bool
    @AccessibilityFocusState private var isRead: Bool
    @State private var drag: AmountDrag?
    /// The field was opened by a digit, which what follows goes after.
    @State private var isSeeded = false
    @State private var slot: CGFloat = 0

    var body: some View {
        Group {
            if draft == nil { number } else { field }
        }
        // As wide as the slot even while the figure is wider, so that it is the
        // slot that is measured.
        .frame(minWidth: 0, maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { slot = $0 }
    }

    private var role: TypeRole { surface == .card ? .amountCard : .amountPage }

    /// The size at which `text` is never clipped under a nudge.
    private func fitted(_ text: String) -> CGFloat {
        let base = role.size(at: textSize)
        return slot > 0 ? AmountFit.size(base: base, slot: slot, text: text) : base
    }

    private var number: some View {
        let words = model.text(value)
        return Text(verbatim: words)
            .type(role, fitted: fitted(words))
            .lineLimit(1)
            .fixedSize()
            .rollsNumber(value)
            .animation(drag == nil ? Motion.quick : nil, value: value)
            .foregroundStyle(surface.ink(trackerLabel))
            .frame(maxWidth: .infinity)
            .contentShape(.rounded(Radius.choice))
            .focusable()
            .focused($isFocused)
            .onChange(of: isFocused) { NSLog("ZZF figure focused \(isFocused)") }
            .onKeyPress(phases: [.down, .repeat], action: press)
            .onTapGesture { write() }
            .gesture(dragging)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(verbatim: A11yText.amountText(value: words, unit: unit)))
            .accessibilityHint(Text(verbatim: hint ?? ""))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(value + model.step)
                case .decrement: set(value - model.step)
                @unknown default: break
                }
            }
            .accessibilityAction { write() }
            .accessibilityFocused(focus ?? $isRead)
    }

    private var field: some View {
        AmountField(
            draft: Binding(get: { draft ?? "" }, set: { if draft != nil { draft = $0 } }),
            role: role, fitted: fitted(draft ?? ""), label: label, surface: surface, isSeeded: isSeeded,
            keep: { finish(keeping: true, returning: $0) }, revert: { finish(keeping: false, returning: true) })
    }

    /// Opens the field on the value, or on the digit that opened it.
    private func write(from seed: String? = nil) {
        isFocused = false
        isSeeded = seed != nil
        draft = seed ?? model.text(value)
    }

    private func finish(keeping: Bool, returning: Bool) {
        NSLog("ZZF ending keeping \(keeping) returning \(returning) draft \(draft ?? "none")")
        // Return takes the focus from the field before it says it was pressed.
        if draft != nil {
            if keeping { keep() } else { draft = nil }
        }
        guard returning else { return }
        (focus ?? $isRead).wrappedValue = true
        NSLog("ZZF finish")
        Task {
            isFocused = true
            NSLog("ZZF asked, focused \(isFocused)")
            for i in 1 ... 6 {
                try? await Task.sleep(for: .milliseconds(60))
                NSLog("ZZF \(i * 60) focused \(isFocused) now \(KeyboardFocus.now) taken \(KeyboardFocus.isTaken)")
                if i == 5, !isFocused { isFocused = true; NSLog("ZZF asked again") }
            }
        }
    }

    private func press(_ key: KeyPress) -> KeyPress.Result {
        NSLog("ZZF figure press \(key.key)")
        switch AmountKeys.action(for: key, model: model, from: value) {
        case .set(let new): set(new)
        case .write(let seed): write(from: seed)
        case nil: return .ignored
        }
        return .handled
    }

    private var dragging: SidewaysDrag {
        SidewaysDrag { dx in
            let start = drag ?? AmountDrag(from: value)
            drag = start
            set(start.value(at: dx, model: model, dragStep: dragStep))
        } onEnd: {
            drag = nil
        }
    }
}

/// One drag of a figure.
nonisolated struct AmountDrag: Equatable, Sendable {
    /// The value it started from.
    var from: Double

    /// The value `dx` points from the start, so that dragging back returns to
    /// it.
    func value(at dx: CGFloat, model: StepperModel, dragStep: CGFloat) -> Double {
        model.rounded(from + jsRound(Double(dx / dragStep)) * model.step)
    }
}

/// What a hardware keyboard does to a figure that has the focus.
nonisolated enum AmountKeys {
    enum Action: Equatable, Sendable {
        case set(Double)
        /// Opens the field, on a digit, "." or "," when that is what opened it.
        case write(String?)
    }

    static func action(for press: KeyPress, model: StepperModel, from value: Double) -> Action? {
        action(for: press.key, characters: press.characters, modifiers: press.modifiers, model: model, from: value)
    }

    static func action(
        for key: KeyEquivalent, characters: String, modifiers: EventModifiers = [], model: StepperModel, from value: Double
    ) -> Action? {
        guard modifiers.isDisjoint(with: [.command, .control, .option]) else { return nil }
        switch key {
        case .leftArrow: return .set(model.rounded(value - model.step))
        case .rightArrow: return .set(model.rounded(value + model.step))
        case .return, .space: return .write(nil)
        default:
            if let new = model.value(for: key, from: value) { return .set(new) }
            guard characters.count == 1, "0123456789.,".contains(characters) else { return nil }
            return .write(characters)
        }
    }
}

/// The figure while it is written in.
private struct AmountField: View {
    @Binding var draft: String
    let role: TypeRole
    let fitted: CGFloat
    let label: String
    let surface: InputSurface
    let isSeeded: Bool
    /// `true` where the focus goes back to the figure: Return, not leaving.
    let keep: (_ returning: Bool) -> Void
    let revert: () -> Void
    @Environment(\.trackerLabel) private var trackerLabel
    @FocusState private var isFocused: Bool
    @State private var selection: TextSelection?

    var body: some View {
        TextField(text: $draft, selection: $selection, prompt: FieldPrompt.text("")) { Text(verbatim: label) }
            .type(role, fitted: fitted)
            .multilineTextAlignment(.center)
            .foregroundStyle(surface.ink(trackerLabel))
            .tint(surface.ink(trackerLabel))
            .background(surface.fieldFill, in: .rounded(Radius.choice))
            .keyboardType(.decimalPad)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($isFocused)
            .onSubmit { keep(true) }
            .onKeyPress(.escape) {
                revert()
                return .handled
            }
            .onAppear {
                isFocused = true
                if !isSeeded { selectAll() }
            }
            .onChange(of: isFocused) { if !isFocused { keep(false) } }
            .accessibilityLabel(Text(verbatim: label))
    }

    /// So that typing replaces the value.
    private func selectAll() {
        let words = draft
        Task { @MainActor in
            guard draft == words else { return }
            selection = TextSelection(range: words.startIndex..<words.endIndex)
        }
    }
}

#Preview("AmountInput") {
    @Previewable @State var km = 5.9
    VStack(spacing: 0) {
        AmountInput(
            value: $km, step: 0.1, unit: "km", label: "Distance in km",
            picks: [PickOption(value: 5, title: "5 km"), PickOption(value: 5.9, title: "5.9 km", sub: "reaches 20"), PickOption(value: 10, title: "10 km")],
            hint: "Drag the number, or tap it to type"
        ) { _ in }
        .padding()
        .background(TrackerLabel.brick.palette.solid)
        AmountInput(value: $km, step: 0.1, decimals: 2, unit: "km", label: "Distance in km", surface: .page) { _ in }
            .padding()
    }
    .trackerLabel(.brick)
}

#Preview("AmountInput, dark, large text") {
    AmountInput(value: .constant(157.4), step: 0.1, unit: "lb", label: "Weight in lb") { _ in }
        .padding()
        .background(TrackerLabel.moss.palette.solid)
        .trackerLabel(.moss)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
