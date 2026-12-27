// The last answer, still changeable, until the next (docs/ios/port/
// 10-design-system.md §9.11; the web's `UndoStrip.jsx`; D2b, DD2): "Mood: Good",
// Undo, Add a note. Keep it mounted while the check-in runs, so that it can say
// the first answer: with nothing to say it takes no room on a phone, and on
// iPad keeps its place, so that the card under it doesn't jump.

import SwiftUI
import TrackerKit

struct UndoStrip: View {
    private let text: String?
    private let name: String?
    private let onUndo: (() -> Void)?
    private let undoLabel: String
    private let onNote: (() -> Void)?
    private let noteLabel: String
    private let layout: LayoutMode?
    private let undoKey: String?
    @Environment(\.layoutMode) private var screenLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - text: "Mood: Good"; `nil` before the first answer.
    ///   - name: Whose answer it is, for VoiceOver: "Undo Mood", "Add a note to
    ///     Mood". The card under it has an "Add a note" of its own.
    ///   - keys: Draws `undoKey` after Undo on iPad, while there is a keyboard.
    init(
        text: String?, name: String? = nil, onUndo: (() -> Void)? = nil, undoLabel: String = DesignStrings.undo, onNote: (() -> Void)? = nil,
        noteLabel: String = DesignStrings.addANote, layout: LayoutMode? = nil, keys: Bool = false, undoKey: String? = nil
    ) {
        self.text = text.flatMap { $0.isEmpty ? nil : $0 }
        self.name = name
        self.onUndo = onUndo
        self.undoLabel = undoLabel
        self.onNote = onNote
        self.noteLabel = noteLabel
        self.layout = layout
        self.undoKey = keys ? undoKey : nil
    }

    private var isPad: Bool { (layout ?? screenLayout) == .desktop }

    var body: some View {
        // At the largest text sizes the buttons go under the words.
        let stacks = textSize.isAccessibilitySize
        let arrangement = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: isPad ? 10 : Space.s2))
        arrangement {
            // Before its buttons, which are taller.
            words.accessibilitySortPriority(1).frame(maxWidth: isPad ? nil : .infinity, alignment: .leading)
            if text != nil {
                FlowLayout(spacing: isPad ? 10 : Space.s2, lineSpacing: 0) { buttons }
                    .fixedSize(horizontal: !stacks, vertical: false)
                    // A button's words start where the words over them do.
                    .padding(.leading, stacks && !isPad ? -10 : 0)
            }
        }
        .padding(.leading, isPad ? Space.s4 : 14)
        .padding(.trailing, isPad ? 5 : Space.s1)
        .padding(.top, stacks && text != nil ? Space.s2 : 0)
        .frame(minHeight: isPad ? Size.undoStripHPad : text == nil ? 0 : Size.undoStripH)
        .foregroundStyle(Palette.checkinInk)
        .background(text == nil ? .clear : Palette.checkinStrip, in: .rounded(isPad ? Radius.undoStripPad : Radius.field))
        .surfaceTone(.checkin)
        .animation(Motion.card.reduced(reduceMotion), value: text)
        .accessibilityElement(children: .contain)
        .onChange(of: text) { if let text { AccessibilityNotification.Announcement(text).post() } }
    }

    /// Keyed by themselves, so each new answer's come in while the old ones go
    /// at once.
    @ViewBuilder private var words: some View {
        HStack(spacing: isPad ? 10 : Space.s2) {
            if let text {
                HStack(spacing: isPad ? 10 : Space.s2) {
                    ConceptIconView(.check, size: 16, relativeTo: .subheadline)
                    Text(verbatim: text).type(isPad ? .rowSm : .secondary, weight: isPad ? .semibold : .bold)
                        // "Strength: same as Thursday" wraps on a phone.
                        .lineLimit(textSize.isAccessibilitySize ? nil : isPad ? 1 : 2)
                        .truncationMode(.tail)
                        .padding(.vertical, isPad ? 0 : Space.s1)
                }
                .accessibilityElement(children: .combine)
                .id(text)
                .transition(
                    .asymmetric(
                        insertion: reduceMotion ? .opacity : .opacity.combined(with: .offset(y: Motion.stripRise)), removal: .identity))
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        if let onUndo {
            Button(action: onUndo) {
                HStack(spacing: 6) {
                    Text(verbatim: undoLabel).type(.secondary, weight: .heavy)
                    if let undoKey, isPad { KbdHint(undoKey) }
                }
            }
            .buttonStyle(UndoStripButtonStyle(isPad: isPad))
            .accessibilityLabel(Text(verbatim: name.map { "\(undoLabel) \($0)" } ?? undoLabel))
            .transition(.opacity)
        }
        if let onNote {
            Button(action: onNote) { Text(verbatim: noteLabel).type(.secondary, weight: .heavy) }
                .buttonStyle(UndoStripButtonStyle(isPad: isPad))
                .accessibilityLabel(Text(verbatim: name.map { "\(noteLabel) to \($0)" } ?? noteLabel))
                .transition(.opacity)
        }
    }
}

private struct UndoStripButtonStyle: ButtonStyle {
    let isPad: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(isPad ? Radius.undoStripButtonPad : Radius.segment)
        let isLit = configuration.isPressed || isHovered
        configuration.label
            .lineLimit(1)
            .padding(.horizontal, isPad ? Space.s3 : 10)
            .frame(minHeight: isPad ? 34 : 40)
            .background(isPad ? (isLit ? Palette.checkinKey : Palette.checkinChip) : (isLit ? Palette.checkinChip : .clear), in: shape)
            .frame(minHeight: Size.target)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .animation(Motion.quick, value: isLit)
    }
}

#Preview("UndoStrip") {
    @Previewable @State var answers = ["Mood: Good", "Run: 5.9 km", "Stretch: done"]
    VStack(spacing: Space.s4) {
        UndoStrip(text: answers.first, onUndo: { answers.append(answers.removeFirst()) }, onNote: {})
        UndoStrip(text: nil)
        UndoStrip(text: answers.first, onUndo: {}, onNote: {}, layout: .desktop, keys: true, undoKey: "U")
    }
    .environment(\.keyboardHintsVisible, true)
    .padding()
    .background(Palette.checkinPage)
}

#Preview("UndoStrip, dark, large text") {
    UndoStrip(text: "Garden log: Planted the garlic", onUndo: {}, onNote: {})
        .padding()
        .background(Palette.checkinPage)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
