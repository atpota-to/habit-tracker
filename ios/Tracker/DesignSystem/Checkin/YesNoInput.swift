// Yes, and the real no (docs/ios/port/10-design-system.md §9.11; the web's
// `YesNoInput.jsx`). A tap logs the answer and the screen moves on: "No, not
// today" is written as a day that was missed, never left unsaid.

import SwiftUI
import TrackerKit

struct YesNoInput: View {
    /// The answer of a yes or no card.
    enum Answer: Sendable { case yes, no }

    private let value: Answer?
    private let yesLabel: String
    private let noLabel: String
    private let label: String
    private let surface: InputSurface
    private let layout: LayoutMode?
    private let onYes: () -> Void
    private let onNo: () -> Void
    @Environment(\.layoutMode) private var screenLayout
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var taps = 0

    /// - Parameters:
    ///   - value: The answer already logged, `nil` for none.
    ///   - label: The question.
    init(
        value: Answer?, yesLabel: String = DesignStrings.yes, noLabel: String = DesignStrings.noNotToday, label: String,
        surface: InputSurface = .card, layout: LayoutMode? = nil, onYes: @escaping () -> Void, onNo: @escaping () -> Void
    ) {
        self.value = value
        self.yesLabel = yesLabel
        self.noLabel = noLabel
        self.label = label
        self.surface = surface
        self.layout = layout
        self.onYes = onYes
        self.onNo = onNo
    }

    private var isPad: Bool { (layout ?? screenLayout) == .desktop }

    var body: some View {
        // At the largest text sizes one goes under the other.
        BoardLayout(columns: .exactly(textSize.isAccessibilitySize ? 1 : 2), gap: isPad ? 10 : Space.s2) {
            answer(.yes, icon: .check, word: yesLabel, action: onYes)
            answer(.no, icon: .dash, word: noLabel, action: onNo)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
        .haptic(.light, trigger: taps)
    }

    private func answer(_ answer: Answer, icon: ConceptIcon, word: String, action: @escaping () -> Void) -> some View {
        Button {
            taps += 1
            action()
        } label: {
            VStack(spacing: 0) {
                ConceptIconView(icon, size: 30, relativeTo: .title3, weight: answer == .yes ? .heavy : nil)
                Spacer(minLength: Space.s2)
                Text(verbatim: word).type(answer == .yes ? .button : .buttonSm).multilineTextAlignment(.center)
            }
            .padding(EdgeInsets(top: Space.s4, leading: Space.s3, bottom: 14, trailing: Space.s3))
            .frame(maxWidth: .infinity, minHeight: surface == .card ? Size.yesNoAnswer : Size.yesNoAnswerPage, maxHeight: .infinity)
        }
        .buttonStyle(AnswerTileStyle(state: value == answer ? .logged : .plain, surface: surface, corner: isPad ? Radius.choice : Radius.button))
        .accessibilityLabel(Text(verbatim: word))
        .accessibilityAddTraits(value == answer ? .isSelected : [])
    }
}

#Preview("YesNoInput") {
    @Previewable @State var answer: YesNoInput.Answer? = .yes
    VStack(spacing: 0) {
        YesNoInput(value: answer, label: "Did you stretch today?") { answer = .yes } onNo: { answer = .no }
            .padding()
            .background(TrackerLabel.moss.palette.solid)
        YesNoInput(value: answer, label: "Did you stretch today?", surface: .page) { answer = .yes } onNo: { answer = .no }
            .padding()
    }
    .trackerLabel(.moss)
}

#Preview("YesNoInput, dark, large text") {
    YesNoInput(value: nil, label: "Did you stretch today?") {} onNo: {}
        .padding()
        .background(TrackerLabel.moss.palette.solid)
        .trackerLabel(.moss)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
