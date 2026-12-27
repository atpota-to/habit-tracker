// A count between a minus and a plus (docs/ios/port/10-design-system.md §9.11;
// the web's `CountInput.jsx`): "6 glasses of 8". The number is a field, so it
// can be typed too.
//
//     CountInput(value: $glasses, unit: "glasses", target: "of 8", label: "Glasses of water today") { log($0) }

import SwiftUI
import TrackerKit

struct CountInput: View {
    @Binding private var value: Double
    private let model: StepperModel
    private let unit: String?
    private let target: String?
    private let label: String
    private let picks: [PickOption<Double>]
    private let picksLabel: String
    private let logLabel: String?
    private let lessLabel: String
    private let moreLabel: String
    private let surface: InputSurface
    private let color: TrackerLabel?
    private let onLog: ((Double) -> Void)?
    private let onTyping: ((Double?) -> Void)?

    /// What is being typed; `nil` until something is.
    @State private var typed: String?
    @State private var changes = 0
    @Environment(\.cardRoom) private var room
    @Environment(\.locale) private var locale

    /// - Parameters:
    ///   - range: From 0 up unless said. An infinite end is no end.
    ///   - step: What the buttons add or take; a step with places lets the
    ///     field take a decimal.
    ///   - target: Read after the unit: "of 8".
    ///   - label: Its name: "Glasses of water today".
    ///   - logLabel: "Log 6 glasses" unless said.
    ///   - color: The colour of the picks and Log on a page.
    ///   - onLog: What Log does with the count; `nil`, where a press on plus is
    ///     the log, draws no Log.
    ///   - onTyping: Told the count being typed, as `AmountInput`'s is.
    init(
        value: Binding<Double>, range: ClosedRange<Double>? = nil, step: Double = 1, unit: String? = nil,
        target: String? = nil, label: String, picks: [PickOption<Double>] = [],
        picksLabel: String = DesignStrings.quickPicks, logLabel: String? = nil, lessLabel: String = DesignStrings.oneLess,
        moreLabel: String = DesignStrings.oneMore, surface: InputSurface = .card, color: TrackerLabel? = nil,
        onLog: ((Double) -> Void)? = nil, onTyping: ((Double?) -> Void)? = nil
    ) {
        _value = value
        model = StepperModel(step: step, decimals: nil, range: range)
        self.unit = unit
        self.target = target
        self.label = label
        self.picks = picks
        self.picksLabel = picksLabel
        self.logLabel = logLabel
        self.lessLabel = lessLabel
        self.moreLabel = moreLabel
        self.surface = surface
        self.color = color
        self.onLog = onLog
        self.onTyping = onTyping
    }

    var body: some View {
        let words = [unit, target].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        VStack(spacing: 10) {
            NumberDial(
                surface: surface, unit: words.isEmpty ? nil : words, lessLabel: lessLabel, moreLabel: moreLabel,
                isAtMin: model.isAtLeast(value), isAtMax: model.isAtMost(value)
            ) { up in
                set(settled() + (up ? model.step : -model.step))
            } number: {
                CountField(
                    value: value, typed: $typed, model: model, unit: unit, label: label, surface: surface, set: set,
                    keep: { _ = settled() })
            }
            if !picks.isEmpty, room != .typing {
                PickGroup(
                    label: picksLabel, options: picks, selection: typed == nil && picks.contains { $0.value == value } ? value : nil,
                    onChange: { typed = nil; set($0) }, onCard: surface == .card, columns: picks.count)
            }
            if let onLog {
                AnswerButton(
                    logLabel ?? A11yText.logLabel(
                        value: model.text(model.committed(typed, over: value, locale: locale) ?? value, locale: locale), unit: unit),
                    surface: surface
                ) { onLog(settled()) }
            }
        }
        .modifier(InputColor(color: color))
        .haptic(.select, trigger: changes)
        .onChange(of: typed) { onTyping?(model.committed(typed, over: value, locale: locale)) }
    }

    /// Keeps what is being typed, and says what the value then is.
    private func settled() -> Double {
        guard typed != nil else { return value }
        let kept = model.committed(typed, over: value, locale: locale) ?? value
        typed = nil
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

private struct CountField: View {
    let value: Double
    @Binding var typed: String?
    let model: StepperModel
    let unit: String?
    let label: String
    let surface: InputSurface
    let set: (Double) -> Void
    let keep: () -> Void

    @Environment(\.trackerLabel) private var trackerLabel
    @Environment(\.cardRoom) private var room
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.locale) private var locale
    @FocusState private var isFocused: Bool
    @State private var selection: TextSelection?
    @State private var slot: CGFloat = 0

    var body: some View {
        TextField(text: text, selection: $selection, prompt: FieldPrompt.text("")) { Text(verbatim: label) }
            .type(role, fitted: fitted)
            .multilineTextAlignment(.center)
            .foregroundStyle(surface.ink(trackerLabel))
            .tint(surface.ink(trackerLabel))
            .background(isFocused ? surface.fieldFill : .clear, in: .rounded(Radius.choice))
            .animation(Motion.quick, value: isFocused)
            .numberKeyboard(places: model.places)
            .submitLabel(.done)
            .focused($isFocused)
            .onSubmit(keep)
            .onKeyPress(keys: StepperKey.keys, action: press)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { slot = $0 }
            .onChange(of: typed) { _, new in
                // The field shows what it was given until its text changes back.
                guard let new else { return }
                if let clean = TypedNumber.cleaned(new, locale: locale, places: model.places) { typed = clean }
            }
            .onChange(of: isFocused) { if isFocused { selectAll() } else { keep() } }
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(verbatim: typed ?? A11yText.amountText(value: model.text(value, locale: locale), unit: unit)))
            .accessibilityAdjustableAction { direction in
                typed = nil
                switch direction {
                case .increment: set(value + model.step)
                case .decrement: set(value - model.step)
                @unknown default: break
                }
            }
    }

    private var role: TypeRole { surface.amountRole(in: room) }

    private var shown: String { typed ?? (isFocused ? model.plain(value) : model.text(value, locale: locale)) }

    private var fitted: CGFloat {
        let base = role.size(at: textSize)
        return slot > 0 ? AmountFit.size(base: base, slot: slot, text: shown) : base
    }

    private var text: Binding<String> {
        Binding(get: { shown }, set: { new in if new != shown { typed = new } })
    }

    /// A press on the number is a wish for another one.
    private func selectAll() {
        let words = shown
        Task { @MainActor in
            guard isFocused, typed == nil else { return }
            selection = TextSelection(range: words.startIndex..<words.endIndex)
        }
    }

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
}

#Preview("CountInput") {
    @Previewable @State var glasses = 6.0
    VStack(spacing: 0) {
        CountInput(value: $glasses, range: 0...12, unit: "glasses", target: "of 8", label: "Glasses of water today") { _ in }
            .padding()
            .background(TrackerLabel.slate.palette.solid)
        CountInput(value: $glasses, unit: "glasses", label: "Glasses of water today", surface: .page).padding()
    }
    .trackerLabel(.slate)
}

#Preview("CountInput, dark, large text") {
    CountInput(value: .constant(12), unit: "glasses", target: "of 8", label: "Glasses of water today") { _ in }
        .padding()
        .background(TrackerLabel.slate.palette.solid)
        .trackerLabel(.slate)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
