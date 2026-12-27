// Last night's unfinished card, offered above the morning's hero (docs/ios/
// port/10-design-system.md §9.11; the web's `CheckinHero.jsx#CheckinCatchUp`;
// D1b).

import SwiftUI
import TrackerKit

struct CheckinCatchUp: View {
    private let color: TrackerLabel?
    private let title: String
    private let text: String?
    private let answerLabel: String
    private let letGoLabel: String
    private let answer: ActionTarget
    private let onLetGo: (() -> Void)?
    private let answerFocus: AccessibilityFocusState<Bool>.Binding?
    private let headingLevel: Int

    /// - Parameters:
    ///   - color: The tracker that is left.
    ///   - onLetGo: `nil` leaves the second button out.
    ///   - answerFocus: Puts VoiceOver on the first button.
    init(
        color: TrackerLabel?, title: String = DesignStrings.catchUpTitle, text: String? = nil,
        answerLabel: String = DesignStrings.answerItNow, letGoLabel: String = DesignStrings.letItGo, answer: ActionTarget,
        onLetGo: (() -> Void)? = nil, answerFocus: AccessibilityFocusState<Bool>.Binding? = nil, headingLevel: Int = 2
    ) {
        self.color = color
        self.title = title
        self.text = text
        self.answerLabel = answerLabel
        self.letGoLabel = letGoLabel
        self.answer = answer
        self.onLetGo = onLetGo
        self.answerFocus = answerFocus
        self.headingLevel = headingLevel
    }

    var body: some View {
        CatchUpPanel {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).type(.row, weight: .heavy).heading(headingLevel)
                if let text { CatchUpWords(text: text) }
            }
            FlowLayout(spacing: Space.s2) {
                ActionLink(target: answer) { Text(verbatim: answerLabel).type(.rowSm, weight: .heavy) }
                    .buttonStyle(CatchUpStyle(isFilled: true))
                    .voiceOverFocused(answerFocus)
                if let onLetGo {
                    Button(action: onLetGo) { Text(verbatim: letGoLabel).type(.rowSm, weight: .bold) }
                        .buttonStyle(CatchUpStyle(isFilled: false))
                }
            }
        }
        .trackerLabel(color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }
}

private struct CatchUpPanel<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.trackerLabel) private var label

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(.horizontal, Space.s4)
            .padding(.vertical, Space.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Palette.ink)
            .background(label.palette.tint, in: .rounded(Radius.choice))
    }
}

private struct CatchUpWords: View {
    let text: String
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Text(verbatim: text).type(.secondary, weight: .medium).foregroundStyle(label.palette.inkDeep)
    }
}

private struct CatchUpStyle: ButtonStyle {
    let isFilled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.chip)
        configuration.label
            .padding(.horizontal, isFilled ? Space.s4 : Space.s3)
            .frame(minHeight: Size.target)
            .background(isFilled ? Palette.surface : .clear, in: shape)
            .innerRing(isFilled ? Palette.lineField : .clear, width: 1.5, in: shape)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape)
            .foregroundStyle(Palette.ink)
    }
}

#Preview("CheckinCatchUp") {
    VStack(spacing: Space.s4) {
        CheckinCatchUp(
            color: .mustard, text: "Garden log is open until noon, and will be dated Sunday.", answer: .perform {},
            onLetGo: {})
        CheckinCatchUp(color: .plum, title: "2 left from last night", answer: .perform {})
            .dynamicTypeSize(.accessibility2)
    }
    .padding()
    .background(Palette.page)
}
