// One segment for each card of a check-in, or for each step of a flow (docs/
// ios/port/10-design-system.md §9.11; the web's `Progress.jsx`; D2, DD2, D8).

import SwiftUI
import TrackerKit

struct SegmentedProgress: View {
    nonisolated enum Surface: Sendable {
        case checkin
        /// A flow on the page.
        case light
    }

    private let segments: ProgressSegments
    private let color: TrackerLabel?
    private let surface: Surface
    private let layout: LayoutMode?
    private let label: String
    private let valueText: String?
    private let showCount: Bool
    private let countText: String?

    @Environment(\.layoutMode) private var screenLayout

    /// - Parameters:
    ///   - current: 1-based, held to `total`.
    ///   - states: One for each, where the ones before the current aren't all
    ///     done: a card put off with Later stays `.todo`.
    ///   - color: The current card's own.
    ///   - valueText: What VoiceOver says of it, "Question 3 of 6" unless given.
    ///   - showCount: Prints "3 of 6" after the bar.
    init(
        total: Int, current: Int, states: [SegmentState]? = nil, color: TrackerLabel? = nil, surface: Surface = .checkin,
        layout: LayoutMode? = nil, label: String = DesignStrings.checkinProgress, valueText: String? = nil,
        showCount: Bool = false, countText: String? = nil
    ) {
        segments = ProgressSegments(total: total, current: current, states: states)
        self.color = color
        self.surface = surface
        self.layout = layout
        self.label = label
        self.valueText = valueText
        self.showCount = showCount
        self.countText = countText
    }

    var body: some View {
        let isPad = (layout ?? screenLayout) == .desktop
        let height = isPad ? Size.progressSegmentHPad : Size.progressSegmentH
        // A few points high, and a finger looking for it needs a target's worth.
        let around = (Size.target - height) / 2
        HStack(spacing: 14) {
            HStack(spacing: isPad ? 5 : 4) {
                ForEach(Array(segments.states.enumerated()), id: \.offset) { _, state in
                    ProgressSegment(state: state, surface: surface)
                }
            }
            .frame(height: height)
            .animation(Motion.fade, value: segments)
            .accessibilityElement(children: .ignore)
            .contentShape(.accessibility, TallerRect(by: around))
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(
                Text(verbatim: valueText ?? A11yText.progressValueText(current: segments.current, total: segments.total)))
            if showCount {
                Text(verbatim: countText ?? A11yText.progressCountText(current: segments.current, total: segments.total))
                    .type(.secondary, weight: .bold)
                    .foregroundStyle(surface == .checkin ? Palette.checkinDim : Palette.dim)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .trackerLabel(color)
    }
}

/// What it is given, and more above and below.
nonisolated private struct TallerRect: Shape {
    let by: CGFloat
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -by)) }
}

private struct ProgressSegment: View {
    let state: SegmentState
    let surface: SegmentedProgress.Surface
    @Environment(\.trackerLabel) private var label

    var body: some View {
        RoundedRectangle.rounded(Radius.progressSegment).fill(fill)
    }

    private var fill: Color {
        switch (state, surface) {
        case (.done, .checkin): Palette.white
        case (.current, .checkin): label.palette.bright
        case (.todo, .checkin): Palette.checkinTrack
        case (.done, .light), (.current, .light): Palette.ink
        case (.todo, .light): Palette.stepTodo
        }
    }
}

#Preview("SegmentedProgress") {
    @Previewable @State var current = 3
    VStack(spacing: Space.s4) {
        SegmentedProgress(total: 6, current: current, color: .plum, showCount: true)
        SegmentedProgress(total: 6, current: 4, states: [.done, .todo, .done], color: .brick, layout: .desktop, showCount: true)
        Button("Next") { current = current % 6 + 1 }.foregroundStyle(Palette.checkinInk)
    }
    .padding()
    .background(Palette.checkinPage)
    SegmentedProgress(
        total: 4, current: 2, surface: .light, label: DesignStrings.steps,
        valueText: A11yText.progressValueText(current: 2, total: 4, noun: "Step"), showCount: true
    )
    .padding()
}
