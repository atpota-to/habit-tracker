// A field for more than a line: a note, a bio, a review (docs/ios/port/
// 10-design-system.md §9.5; the web's `TextArea.jsx`). It grows with what is
// written.

import SwiftUI
import TrackerKit

struct ConceptTextArea: View {
    private let label: String
    private let note: String?
    private let hideLabel: Bool
    @Binding private var text: String
    private let prompt: String?
    private let hint: String?
    private let error: String?
    private let minLines: Int
    private let maxLength: Int?
    private let showCount: Bool
    private let active: Bool
    private let disabled: Bool
    private let readOnly: Bool
    private let startsTyping: Bool

    @FocusState private var isFocused: Bool
    @State private var placing: Task<Void, Never>?
    @Environment(\.isEnabled) private var isEnabled
    /// The room it keeps while empty: its lines of 22, or three of the body's
    /// 21 where it asks for fewer.
    @ScaledMetric private var minHeight: CGFloat

    /// - Parameters:
    ///   - minLines: How many lines high it is while empty.
    ///   - maxLength: The most it takes, in UTF-16 units. A value already over
    ///     it stays whole until it is edited down.
    ///   - showCount: Says how much room is left from the start, not only in
    ///     the last fifth.
    ///   - startsTyping: The field takes the keys as it comes up.
    init(
        label: String, note: String? = nil, hideLabel: Bool = false, text: Binding<String>, prompt: String? = nil,
        hint: String? = nil, error: String? = nil, minLines: Int = 3, maxLength: Int? = nil, showCount: Bool = false,
        active: Bool = false, disabled: Bool = false, readOnly: Bool = false,
        startsTyping: Bool = false
    ) {
        self.label = label
        self.note = note
        self.hideLabel = hideLabel
        _text = text
        self.prompt = prompt
        self.hint = hint
        self.error = error
        self.minLines = minLines
        self.maxLength = maxLength
        self.showCount = showCount
        self.active = active
        self.disabled = disabled
        self.readOnly = readOnly
        self.startsTyping = startsTyping
        _minHeight = ScaledMetric(
            wrappedValue: max(CGFloat(minLines) * TypeRole.row.spec.line, 3 * TypeRole.body.spec.line),
            relativeTo: TypeRole.row.spec.style ?? .body)
    }

    var body: some View {
        let isOff = disabled || !isEnabled
        FieldStack(label: label, note: note, hideLabel: hideLabel, hint: hint, error: error, isTyping: isFocused) {
            input(isOff: isOff)
                .foregroundStyle(isOff ? Palette.dim : Palette.ink)
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
                .accessibilityLabel(Text(verbatim: FieldLabel.name(label, note: note)))
                .accessibilityHint(Text(verbatim: FieldHint.join(error, hint, count)))
                .padding(.horizontal, Space.s4)
                .padding(.vertical, Space.s3)
                .onTapBehind(isEnabled: !isOff && !readOnly) { startTyping() }
                .modifier(FieldBox(isFocused: isFocused || active, isInvalid: error != nil, isReadOnly: readOnly, isDisabled: isOff))
        } after: {
            // The field's own hint says it while it shows.
            CharCount(length: text.utf16.count, max: maxLength, always: showCount).accessibilityHidden(true)
        }
        .textCap(maxLength, on: $text, isEditing: isFocused)
        .onAppear { if startsTyping, !isOff { startTyping() } }
        .onChange(of: isFocused) { _, isFocused in if !isFocused { placing?.cancel() } }
    }

    /// The blank part was touched, or the field takes the keys by itself:
    /// typing goes on after what is written. A touch in the words says where.
    private func startTyping() {
        isFocused = true
        placing?.cancel()
        placing = Task { await FirstResponder.writeOn { text } }
    }

    @ViewBuilder private func input(isOff: Bool) -> some View {
        if readOnly {
            Text(verbatim: text).type(.row, weight: .regular).textSelection(.enabled)
                .accessibilityValue(Text(verbatim: text))
        } else {
            // As high as its words: a touch in blank lines of its own puts the
            // caret before the first word.
            TextField(text: $text, prompt: Text(verbatim: prompt ?? "").foregroundStyle(.clear), axis: .vertical) { Text(verbatim: label) }
                .lineLimit(1...)
                .focused($isFocused)
                .writingToolsBehavior(.complete)
                .modifier(CaretByTouch(text: text, isFocused: isFocused))
                .disabled(isOff)
                .modifier(PromptBehind(words: FieldPrompt.text(prompt ?? ""), isShown: text.isEmpty))
                .type(.row, weight: .regular)
        }
    }

    private var count: String? {
        guard let maxLength, A11yText.countShows(length: text.utf16.count, max: maxLength, always: showCount) else { return nil }
        return A11yText.charCountText(length: text.utf16.count, max: maxLength)
    }
}

#Preview("ConceptTextArea") {
    @Previewable @State var bio = "Runs before breakfast, mostly."
    ScrollView {
        VStack(spacing: Space.s4) {
            ConceptTextArea(label: "Note", text: .constant(""), prompt: "How it went")
            ConceptTextArea(label: "Bio", text: $bio, maxLength: 40, showCount: true)
        }
        .padding()
    }
    .background(Palette.page)
}
