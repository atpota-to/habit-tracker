// The steps of an iPad flow, down the side of its form (docs/ios/port/
// 10-design-system.md §9.12; the web's `StepList.jsx`): What kind, Details,
// Goal, When and who. On iPhone the bar's "2 of 4" says it, and this isn't
// drawn.

import SwiftUI
import TrackerKit

struct FlowStep: Identifiable {
    nonisolated enum State: Sendable {
        case done, current, todo
    }

    var id: String
    var title: String
    /// What was chosen there, or what waits: "An amount", "Optional".
    var value: String?
    var state: State
    /// Goes back to a done one.
    var onSelect: (() -> Void)?

    init(id: String, title: String, value: String? = nil, state: State = .todo, onSelect: (() -> Void)? = nil) {
        self.id = id
        self.title = title
        self.value = value
        self.state = state
        self.onSelect = onSelect
    }
}

struct StepList: View {
    private let steps: [FlowStep]
    private let label: String
    private let changeLabel: String
    @Environment(\.layoutMode) private var layout

    init(
        steps: [FlowStep], label: String = DesignStrings.steps, changeLabel: String = DesignStrings.changeIt
    ) {
        self.steps = steps
        self.label = label
        self.changeLabel = changeLabel
    }

    var body: some View {
        if layout == .desktop {
            VStack(spacing: Space.s1) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    row(step, number: index + 1)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: label))
        }
    }

    @ViewBuilder private func row(_ step: FlowStep, number: Int) -> some View {
        if step.state == .done, let onSelect = step.onSelect {
            Button(action: onSelect) { StepLine(step: step, number: number) }
                .buttonStyle(StepLineStyle())
                .accessibilityLabel(
                    Text(verbatim: A11yText.stepAccessibilityName(
                        title: step.title, value: step.value, changeLabel: changeLabel)))
        } else {
            StepLine(step: step, number: number)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    Text(verbatim: A11yText.stepPrefix(number: number, done: step.state == .done) + step.title))
                .accessibilityValue(Text(verbatim: step.value ?? ""))
                .accessibilityAddTraits(step.state == .current ? .isSelected : [])
        }
    }
}

private struct StepLine: View {
    let step: FlowStep
    let number: Int

    var body: some View {
        HStack(spacing: Space.s3) {
            disc
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: step.title)
                    .type(.rowSm, weight: step.state == .todo ? .bold : .heavy)
                    .foregroundStyle(step.state == .todo ? Palette.dim : Palette.ink)
                if let value = step.value {
                    Text(verbatim: value).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, Space.s2)
        .frame(minHeight: 60)
        .background(step.state == .current ? Palette.surface : .clear, in: .rounded(Radius.field))
        .innerRing(step.state == .current ? Palette.ink : .clear, width: 2, in: .rounded(Radius.field))
    }

    private var disc: some View {
        Group {
            if step.state == .done {
                ConceptIconView(.check, size: 14, weight: .heavy, scales: false).foregroundStyle(Palette.ink)
            } else {
                // As large as the disc has room for.
                Text(verbatim: String(number)).type(.secondary, weight: .heavy).dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .foregroundStyle(step.state == .current ? Palette.onInk : Palette.dim)
            }
        }
        .frame(width: 30, height: 30)
        .background(discFill, in: .circle)
        .innerRing(step.state == .todo ? Palette.lineField : .clear, width: 1.5, in: .circle)
    }

    private var discFill: Color {
        switch step.state {
        case .done: Palette.fillOn
        case .current: Palette.ink
        case .todo: .clear
        }
    }
}

private struct StepLineStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.field)
        configuration.label.contentShape(shape).pressState(configuration.isPressed, in: shape)
    }
}

#Preview("StepList", traits: .fixedLayout(width: 260, height: 320)) {
    StepList(steps: [
        FlowStep(id: "kind", title: "What kind", value: "An amount", state: .done) {},
        FlowStep(id: "details", title: "Details", state: .current),
        FlowStep(id: "goal", title: "Goal", value: "Optional"),
        FlowStep(id: "when", title: "When and who", value: "Check-in and sharing"),
    ])
    .environment(\.layoutMode, .desktop)
    .padding()
    .background(Palette.canvas)
}
