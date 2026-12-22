// A yes or no a day, as boxes (docs/ios/port/10-design-system.md §9.8; the
// web's `charts/DayBoxes.jsx`). Artboards D5 "Meditate" and DD3 "Stretch";
// with `todo`, a project's steps (D5 "Kitchen reno").

import SwiftUI
import TrackerKit

struct DayBoxes: View {
    enum Size { case sm, md }
    enum Tone { case tint, solid }

    private let days: [DayBoxState]
    private let columns: Int
    private let size: Size
    private let tone: Tone
    private let label: String?
    private let noun: String?
    @Environment(\.trackerLabel) private var trackerLabel

    /// - Parameters:
    ///   - columns: How many to a row: 14 days in 7 make two rows.
    ///   - label: What it says; "5 of 6 days done, today not yet" when `nil`.
    ///   - noun: What is counted there: days, or steps when a box is `todo`,
    ///     unless given.
    init(
        days: [DayBoxState], columns: Int = 7, size: Size = .md, tone: Tone = .tint, label: String? = nil,
        noun: String? = nil
    ) {
        self.days = days
        self.columns = max(columns, 1)
        self.size = size
        self.tone = tone
        self.label = label
        self.noun = noun
    }

    var body: some View {
        let gap: CGFloat = size == .sm ? 4 : 5
        VStack(spacing: gap) {
            ForEach(Array(stride(from: 0, to: days.count, by: columns)), id: \.self) { start in
                HStack(spacing: gap) {
                    ForEach(start..<start + columns, id: \.self) { i in
                        if i < days.count { box(days[i]) } else { Color.clear }
                    }
                }
                .frame(height: size == .sm ? 13 : 16)
            }
        }
        .chartElement(label ?? A11yText.dayBoxesText(days: days, noun: noun))
    }

    @ViewBuilder private func box(_ state: DayBoxState) -> some View {
        let shape = RoundedRectangle.rounded(size == .sm ? Radius.dayBoxSmall : Radius.dayBox)
        let palette = trackerLabel.palette
        let done = tone == .solid ? palette.onSolid : palette.mark
        let faint = tone == .solid ? palette.onSolid.opacity(0.4) : palette.soft
        switch state {
        case .done: shape.fill(done)
        case .todo: shape.fill(faint)
        case .missed:
            Color.clear.innerRing(
                tone == .solid ? palette.onSolid.opacity(0.55) : trackerLabel.mix(.missLine), width: 2, in: shape)
        case .pending: Color.clear.dashedOutline(done, in: shape)
        case .future: Color.clear.innerRing(faint, width: 1.5, in: shape).opacity(0.6)
        }
    }
}

#Preview("DayBoxes") {
    let states: [DayBoxState] = [.missed, .done, .done, .done, .pending, .future, .future]
    VStack(spacing: Space.s4) {
        DayBoxes(days: states)
            .padding().background(TrackerLabel.moss.palette.tint, in: .rounded(Radius.card))
        DayBoxes(days: Array(repeating: .done, count: 5) + Array(repeating: .todo, count: 4), columns: 9, size: .sm)
            .padding().background(TrackerLabel.moss.palette.tint, in: .rounded(Radius.card))
        DayBoxes(days: states, tone: .solid)
            .padding().background(TrackerLabel.moss.palette.solid, in: .rounded(Radius.card))
    }
    .trackerLabel(.moss)
    .padding()
}

#Preview("DayBoxes, dark") {
    DayBoxes(days: [.missed, .done, .done, .todo, .pending, .future, .future])
        .padding().background(TrackerLabel.moss.palette.tint, in: .rounded(Radius.card))
        .trackerLabel(.moss)
        .padding()
        .preferredColorScheme(.dark)
}
