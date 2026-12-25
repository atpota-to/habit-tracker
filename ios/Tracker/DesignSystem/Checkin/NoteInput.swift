// A few lines and Log (docs/ios/port/10-design-system.md §9.11; the web's
// `NoteInput.jsx`): a journal's card, and the "Add a note" field.
//
//     NoteInput(text: $note, label: "Anything from the garden?", hideLabel: true) { log($0) }

import SwiftUI
import TrackerKit

struct NoteInput: View {
    @Binding private var text: String
    private let logLabel: String
    private let allowEmpty: Bool
    private let label: String
    private let hideLabel: Bool
    private let prompt: String?
    private let hint: String?
    private let minLines: Int
    private let maxLength: Int?
    private let surface: InputSurface
    private let focus: FocusState<Bool>.Binding?
    private let onLog: ((String) -> Void)?

    @FocusState private var ownFocus: Bool
    @State private var placing: Task<Void, Never>?
    @Environment(\.trackerLabel) private var trackerLabel
    @Environment(\.cardRoom) private var room
    @ScaledMetric(relativeTo: .callout) private var line: CGFloat = 22

    /// - Parameters:
    ///   - allowEmpty: Lets an empty note be logged.
    ///   - label: Its name: the card's question, or words over it.
    ///   - hideLabel: Drops the name over the field, where the question says it.
    ///   - hint: What VoiceOver adds: the card's hint, drawn elsewhere.
    ///   - minLines: How many lines high it is while empty.
    ///   - maxLength: The most it takes, in UTF-16 units.
    ///   - focus: The screen's hold on it, to put the keyboard up after "Add a
    ///     note".
    ///   - onLog: What Log does with the note; `nil` draws no Log.
    init(
        text: Binding<String>, logLabel: String = DesignStrings.log, allowEmpty: Bool = false, label: String,
        hideLabel: Bool = false, prompt: String? = nil, hint: String? = nil, minLines: Int = 4, maxLength: Int? = nil,
        surface: InputSurface = .card, focus: FocusState<Bool>.Binding? = nil, onLog: ((String) -> Void)? = nil
    ) {
        _text = text
        self.logLabel = logLabel
        self.allowEmpty = allowEmpty
        self.label = label
        self.hideLabel = hideLabel
        self.prompt = prompt
        self.hint = hint
        self.minLines = minLines
        self.maxLength = maxLength
        self.surface = surface
        self.focus = focus
        self.onLog = onLog
    }

    var body: some View {
        VStack(alignment: .leading, spacing: room == .typing ? Space.s2 : 10) {
            if !hideLabel {
                Text(verbatim: label).type(.caption, weight: .bold).foregroundStyle(surface.dim(trackerLabel))
                    .accessibilityHidden(true)
            }
            field
            if let maxLength, A11yText.countShows(length: length, max: maxLength) {
                NoteCount(length: length, max: maxLength, surface: surface)
            }
            if let onLog {
                AnswerButton(logLabel, surface: surface) { onLog(text) }
                    .disabled(isEmpty && !allowEmpty)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .textCap(maxLength, on: $text, isEditing: isFocused)
    }

    private var length: Int { text.utf16.count }
    private var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }
    private var isFocused: Bool { (focus ?? $ownFocus).wrappedValue }

    private var field: some View {
        let l = trackerLabel.palette
        let shape: RoundedRectangle = .rounded(Radius.field)
        let isOnCard = surface == .card
        return TextField(text: $text, prompt: Text(verbatim: prompt ?? "").foregroundStyle(.clear), axis: .vertical) { Text(verbatim: label) }
            // As high as its words, as `ConceptTextArea`'s: what is under them is
            // the box's, which writes on.
            .lineLimit(1...)
            .focused(focus ?? $ownFocus)
            .writingToolsBehavior(.complete)
            .modifier(CaretByTouch(text: text, isFocused: isFocused))
            .modifier(PromptBehind(words: promptText, isShown: text.isEmpty))
            .type(.row, weight: .medium)
            .foregroundStyle(surface.ink(trackerLabel))
            .tint(surface.ink(trackerLabel))
            .frame(maxWidth: .infinity, minHeight: room == .typing ? line : max(line * CGFloat(minLines), 92), alignment: .topLeading)
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityHint(Text(verbatim: spokenHint))
            .padding(.horizontal, Space.s4)
            .padding(.vertical, room == .typing ? 11 : 14)
            .onTapBehind {
                (focus ?? $ownFocus).wrappedValue = true
                placing?.cancel()
                placing = Task { await FirstResponder.writeOn { text } }
            }
            .background(isOnCard ? Palette.onSolidWash : Palette.surface, in: shape)
            .innerRing(
                isOnCard ? (isFocused ? l.onSolid : l.onSolidLine) : (isFocused ? Palette.ink : Palette.lineField),
                width: isOnCard ? (isFocused ? 2.5 : 1.5) : (isFocused ? 2 : 1), in: shape)
            .onChange(of: isFocused) { _, isFocused in if !isFocused { placing?.cancel() } }
    }

    private var promptText: Text {
        let prompt = prompt ?? ""
        return surface == .card
            ? Text(verbatim: prompt).foregroundStyle(trackerLabel.palette.onSolidDim.opacity(0.85)) : FieldPrompt.text(prompt)
    }

    private var spokenHint: String {
        let count = maxLength.flatMap {
            A11yText.countShows(length: length, max: $0) ? A11yText.charCountText(length: length, max: $0) : nil
        }
        return FieldHint.join(hint, count)
    }
}

/// `CharCount`'s words, in the colour of what the note is on.
private struct NoteCount: View {
    let length: Int
    let max: Int
    let surface: InputSurface
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Text(verbatim: A11yText.charCountText(length: length, max: max))
            .type(.caption, weight: .semibold)
            .foregroundStyle(surface.dim(label))
            .frame(maxWidth: .infinity, alignment: .trailing)
            // The field's own hint says it.
            .accessibilityHidden(true)
            .onChange(of: Swift.max(0, max - length)) { was, left in
                guard CharCount.isWorthHearing(left: left, was: was) else { return }
                AccessibilityNotification.Announcement(A11yText.charCountText(length: length, max: max)).post()
            }
    }
}

#Preview("NoteInput") {
    @Previewable @State var note = "The first frost took the basil."
    VStack(spacing: 0) {
        NoteInput(text: $note, label: "Anything from the garden?", maxLength: 40) { _ in }
            .padding()
            .background(TrackerLabel.mustard.palette.solid)
        NoteInput(text: .constant(""), label: "Note", prompt: "How it went", surface: .page) { _ in }.padding()
    }
    .trackerLabel(.mustard)
}

#Preview("NoteInput, dark, large text") {
    NoteInput(text: .constant(""), label: "Anything from the garden?", prompt: "A line is plenty") { _ in }
        .padding()
        .background(TrackerLabel.mustard.palette.solid)
        .trackerLabel(.mustard)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
