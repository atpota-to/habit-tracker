// A label over a box to type in (docs/ios/port/10-design-system.md §9.5; the
// web's `Field.jsx`), and the label and messages on their own, for a control
// that isn't a text field.

import SwiftUI
import TrackerKit

nonisolated enum FieldKind: Sendable, CaseIterable {
    case text
    /// A decimal pad. The screen reads what is typed with `typedNumber`, as the
    /// viewer's language writes numbers.
    case number
    case email, url
}

/// A field's label, or that of a Segmented or the swatches: "How precise",
/// "fixed once you log".
struct FieldLabel: View {
    private let text: String
    private let note: String?

    init(_ text: String, note: String? = nil) {
        self.text = text
        self.note = note
    }

    var body: some View {
        // The note is a weight lighter, and wraps with the words before it.
        Text("\(Text(verbatim: text))\(noteRun)")
            .type(.caption, weight: .bold)
            .foregroundStyle(Palette.dim)
            .padding(.leading, Space.s1)
            .accessibilityLabel(Text(verbatim: Self.name(text, note: note)))
    }

    private var noteRun: Text {
        guard let note else { return Text(verbatim: "") }
        return Text(verbatim: " \(DesignStrings.noteSeparator) \(note)").font(TypeRole.caption.font(weight: .medium))
    }

    /// The words VoiceOver reads for a label and its note.
    static func name(_ text: String, note: String?) -> String {
        [text, note].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A label over a control that says the same: VoiceOver hears it once, as the
/// control's name. Where controls share a line it is read as well, as the web's
/// label is: the system's audit takes one hidden there for words left unread.
private struct NamesItsControl: ViewModifier {
    @Environment(\.controlsShareALine) private var sharesLine

    func body(content: Content) -> some View { content.accessibilityHidden(!sharesLine) }
}

extension View {
    func namesItsControl() -> some View { modifier(NamesItsControl()) }
}

/// The lines under a field: a hint, an error, or both. VoiceOver hears an error
/// when it comes.
struct FieldMessages: View {
    private let hint: String?
    private let error: String?

    init(hint: String? = nil, error: String? = nil) {
        self.hint = hint
        self.error = error
    }

    var body: some View {
        if hint != nil || error != nil {
            VStack(alignment: .leading, spacing: 6) {
                if let hint {
                    Text(verbatim: hint).type(.caption).foregroundStyle(Palette.dim)
                }
                if let error {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        ConceptIconView(.alert, size: 16, relativeTo: .footnote)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                        Text(verbatim: error).type(.caption, weight: .bold)
                    }
                    .foregroundStyle(Palette.ink)
                }
            }
            .padding(.horizontal, Space.s1)
        }
    }
}

struct ConceptField<Trailing: View>: View {
    private let label: String
    private let name: String?
    private let note: String?
    private let hideLabel: Bool
    @Binding private var text: String
    private let prompt: String?
    private let hint: String?
    private let error: String?
    private let unit: String?
    private let kind: FieldKind
    private let leading: ConceptIcon?
    private let trailing: Trailing
    private let active: Bool
    private let disabled: Bool
    private let readOnly: Bool
    private let maxLength: Int?
    private let focus: FocusState<Bool>.Binding?

    @FocusState private var isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - label: Its name, which VoiceOver reads even where `hideLabel` keeps
    ///     it off the screen.
    ///   - name: What VoiceOver reads instead, where the label alone doesn't say
    ///     whose it is: "Question for Water".
    ///   - note: A word on the label: "optional".
    ///   - unit: After what is typed: "km".
    ///   - trailing: A control inside the box, after everything else.
    ///   - active: Draws it as focused: the field a flow is about.
    ///   - readOnly: A setting that can't change any more: its value stays ink
    ///     and can be copied, not edited.
    ///   - maxLength: The most it takes, in UTF-16 units.
    ///   - focus: The screen's own hold on its focus. A screen of several uses
    ///     `.focused(_:equals:)` on the field instead.
    init(
        label: String, name: String? = nil, note: String? = nil, hideLabel: Bool = false, text: Binding<String>, prompt: String? = nil,
        hint: String? = nil, error: String? = nil, unit: String? = nil, kind: FieldKind = .text,
        leading: ConceptIcon? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        active: Bool = false, disabled: Bool = false, readOnly: Bool = false, maxLength: Int? = nil,
        focus: FocusState<Bool>.Binding? = nil
    ) {
        self.label = label
        self.name = name
        self.note = note
        self.hideLabel = hideLabel
        _text = text
        self.prompt = prompt
        self.hint = hint
        self.error = error
        self.unit = unit
        self.kind = kind
        self.leading = leading
        self.trailing = trailing()
        self.active = active
        self.disabled = disabled
        self.readOnly = readOnly
        self.maxLength = maxLength
        self.focus = focus
    }

    var body: some View {
        let isOff = disabled || !isEnabled
        FieldStack(label: label, note: note, hideLabel: hideLabel, hint: hint, error: error, isTyping: isFocused) {
            HStack(spacing: 10) {
                if let leading { ConceptIconView(leading, relativeTo: .callout).foregroundStyle(Palette.dim) }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    input(isOff: isOff)
                        .accessibilityLabel(Text(verbatim: FieldLabel.name(name ?? label, note: note)))
                        .accessibilityHint(Text(verbatim: FieldHint.join(unit, error, hint)))
                        // Before a button in its box, which is taller than its line.
                        .accessibilitySortPriority(hasTrailing ? 1 : 0)
                    if let unit {
                        Text(verbatim: unit).type(.row).foregroundStyle(Palette.dim).fixedSize()
                            .accessibilityHidden(true)
                    }
                }
                trailing
            }
            .modifier(ReadInOrder(isOn: hasTrailing))
            .padding(.horizontal, Space.s4)
            .frame(minHeight: Size.fieldH)
            .modifier(
                FieldBox(
                    isFocused: isFocused || active, isInvalid: error != nil, isReadOnly: readOnly, isDisabled: isOff
                ) { isFocused = true })
        }
        .textCap(maxLength, on: $text, isEditing: isFocused)
    }

    private var hasTrailing: Bool { Trailing.self != EmptyView.self }

    @ViewBuilder private func input(isOff: Bool) -> some View {
        if readOnly {
            // An empty one keeps its line, which the unit stands on.
            Text(verbatim: text.isEmpty ? " " : text)
                .type(.row, weight: .semibold)
                .foregroundStyle(isOff ? Palette.dim : Palette.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityValue(Text(verbatim: text))
        } else {
            let wraps = WrappedPrompt.isNeeded(for: prompt, at: textSize)
            let whole = kind == .text && WrappedPrompt.isNeeded(for: text, at: textSize)
            let color = isOff ? Palette.dim : Palette.ink
            TextField(text: $text, prompt: FieldPrompt.text(wraps ? "" : prompt ?? "")) { Text(verbatim: label) }
                .type(.row, weight: .semibold)
                .foregroundStyle(whole && !isFocused ? Color.clear : color)
                .modifier(Typing(kind: kind))
                // A name, a unit, a handle: there is nothing to rewrite.
                .writingToolsBehavior(.disabled)
                .focused($isFocused)
                .modifier(FocusedToo(focus: focus))
                .disabled(isOff)
                .modifier(WrappedPrompt(words: wraps ? prompt : nil, isShown: text.isEmpty))
                .modifier(WrappedValue(words: whole ? text : nil, color: color, isShown: !isFocused))
        }
    }
}

// MARK: - The parts a field and a text area share

enum FieldPrompt {
    /// What an empty field shows: lighter than a value. A field with none
    /// passes `""`, or SwiftUI shows its label there.
    static func text(_ words: String) -> Text {
        Text(verbatim: words).font(TypeRole.row.font(weight: .regular)).foregroundStyle(Palette.placeholder)
    }
}

/// The prompt of a field of one line at the largest text sizes: the system
/// shrinks one that doesn't fit, so it is drawn behind the field instead, on as
/// many lines as it takes. It stays there under what is typed, so that the box
/// keeps its height.
struct WrappedPrompt: ViewModifier {
    /// None where the field draws its own.
    let words: String?
    var role: TypeRole = .row
    let isShown: Bool
    /// The field stays as tall once there is text. A search gives the room to
    /// what it found.
    var keepsItsRoom = true
    @Environment(\.dynamicTypeSize) private var textSize

    nonisolated static func isNeeded(for prompt: String?, at size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize && prompt?.isEmpty == false
    }

    func body(content: Content) -> some View {
        ZStack(alignment: .leading) {
            if let words, isShown || keepsItsRoom {
                Text(verbatim: words).type(role, weight: .regular).foregroundStyle(Palette.placeholder)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, Space.s2)
                    .opacity(isShown ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            // A line as tall as the box puts the caret on its ring.
            content.padding(.vertical, textSize.isAccessibilitySize ? Space.s2 : 0)
        }
    }
}

/// What a field of one line holds, at the largest text sizes: the system cuts
/// words that don't fit, so while nobody types in it they are drawn behind the
/// field, whole. They stay there under what is typed, so that the box keeps its
/// height.
struct WrappedValue: ViewModifier {
    /// None where the field draws its own.
    let words: String?
    let color: Color
    let isShown: Bool

    func body(content: Content) -> some View {
        ZStack(alignment: .leading) {
            if let words {
                Text(verbatim: words).type(.row, weight: .semibold).foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, Space.s2)
                    .opacity(isShown ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            content
        }
    }
}

/// The prompt of a field of more than one line: the system cuts one at the end
/// of its first line, so the words are drawn behind the field, on as many lines
/// as they take. The field's own is there still, in no colour, for VoiceOver.
struct PromptBehind: ViewModifier {
    let words: Text
    /// Under what is typed they keep their room, so that the box keeps its height.
    let isShown: Bool

    func body(content: Content) -> some View {
        ZStack(alignment: .topLeading) {
            words
                .fixedSize(horizontal: false, vertical: true)
                .opacity(isShown ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            content
        }
    }
}

nonisolated enum FieldHint {
    /// What describes a field, one after another: its unit, its error, its hint.
    static func join(_ parts: String?...) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }
            .map { ".!?…".contains($0.last!) ? $0 : "\($0)." }
            .joined(separator: " ")
    }
}

/// The label over the box and the messages under it. The label is part of the
/// field's own name, so VoiceOver doesn't stop at it too.
struct FieldStack<Box: View, After: View>: View {
    let label: String
    let note: String?
    let hideLabel: Bool
    let hint: String?
    let error: String?
    let isTyping: Bool
    @ViewBuilder let box: Box
    @ViewBuilder let after: After

    init(
        label: String, note: String?, hideLabel: Bool, hint: String?, error: String?, isTyping: Bool = false, @ViewBuilder box: () -> Box,
        @ViewBuilder after: () -> After = { EmptyView() }
    ) {
        self.label = label
        self.note = note
        self.hideLabel = hideLabel
        self.hint = hint
        self.error = error
        self.isTyping = isTyping
        self.box = box()
        self.after = after()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !hideLabel { FieldLabel(label, note: note).namesItsControl() }
            box
            // Not with nothing to say: what a modifier is on takes the stack's spacing.
            if hint != nil || error != nil {
                FieldMessages(hint: hint, error: error).staysInViewUnderTyping(isTyping && error != nil)
            }
            after
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: error, initial: false) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
    }
}

/// The box round what is typed: it draws the focus, and a press anywhere in it
/// starts typing.
struct FieldBox: ViewModifier {
    let isFocused: Bool
    let isInvalid: Bool
    let isReadOnly: Bool
    let isDisabled: Bool
    var radius: CGFloat = Radius.field
    /// What a touch anywhere in the box does, its field's own touches too.
    var startTyping: (() -> Void)?

    func body(content: Content) -> some View {
        let shape: RoundedRectangle = .rounded(radius)
        let ring = ring
        content
            .background(isReadOnly || isDisabled ? Palette.sunken : Palette.surface, in: shape)
            .innerRing(ring.color, width: ring.width, in: shape)
            .animation(Motion.quick, value: ring.width)
            .contentShape(shape)
            .gesture(TapGesture().onEnded { startTyping?() }, isEnabled: startTyping != nil && !isDisabled && !isReadOnly)
    }

    private var ring: (color: Color, width: CGFloat) {
        if isDisabled { return (Palette.line, 1) }
        if isReadOnly { return isFocused ? (Palette.lineField, 2) : (Palette.line, 1) }
        return isFocused || isInvalid ? (Palette.ink, 2) : (Palette.lineField, 1)
    }
}

/// The keyboard for what is typed.
private struct Typing: ViewModifier {
    let kind: FieldKind

    func body(content: Content) -> some View {
        switch kind {
        case .text: content
        case .number:
            content.numberKeyboard().textInputAutocapitalization(.never)
        case .email:
            content.keyboardType(.emailAddress).textContentType(.emailAddress)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
        case .url:
            content.keyboardType(.URL).textContentType(.URL)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
        }
    }
}

/// The screen's own hold on a field's focus, beside the field's.
struct FocusedToo: ViewModifier {
    let focus: FocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let focus { content.focused(focus) } else { content }
    }
}

#Preview("ConceptField") {
    @Previewable @State var name = "Run"
    @Previewable @State var weight = "71.4"
    @Previewable @State var goal = "twenty"
    ScrollView {
        VStack(spacing: Space.s4) {
            ConceptField(label: "Name", text: $name)
            ConceptField(label: "Description", note: "optional", text: .constant(""), prompt: "What it is for")
            ConceptField(
                label: "Weight", text: $weight, hint: "Your last was 71.6 kg on Friday.", unit: "kg", kind: .number)
            ConceptField(label: "Goal", text: $goal, error: "Use a number, like 20.", unit: "km", kind: .number)
            ConceptField(label: "Unit", note: "fixed once you log", text: .constant("km"), readOnly: true)
            ConceptField(label: "Unit", text: .constant("km"), disabled: true)
        }
        .padding()
    }
    .background(Palette.page)
}

#Preview("ConceptField, dark, large text") {
    ConceptField(label: "Goal", text: .constant("twenty"), error: "Use a number, like 20.", unit: "km", kind: .number)
        .padding()
        .background(Palette.page)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
