// Ratings or scores as a line with dots (docs/ios/port/10-design-system.md
// §9.8; the web's `charts/MiniLine.jsx`). Artboards D2, D5, DD2 and DD3,
// "Mood".

import SwiftUI
import TrackerKit

struct MiniLine: View {
    typealias Tone = WeekChartTone

    private let values: [Double?]
    private let labels: [String]?
    private let longLabels: [String]?
    private let todayIndex: Int?
    private let min: Double
    private let max: Double
    private let pending: Bool
    private let baseline: Double?
    private let height: CGFloat
    private let tone: Tone
    private let label: String?
    private let format: @Sendable (Double) -> String
    @Environment(\.trackerLabel) private var trackerLabel

    /// - Parameters:
    ///   - values: A score a day; `nil` breaks the line. A 0 is a score.
    ///   - todayIndex: Which day is today; the last, unless given.
    ///   - min: The lowest a score can be, and `max` the highest.
    ///   - pending: Today is still to come: a hollow dot, while it has no
    ///     score.
    ///   - baseline: The average, dashed across.
    ///   - height: The plot's height, without the letters.
    init(
        values: [Double?], labels: [String]? = nil, longLabels: [String]? = nil, todayIndex: Int? = nil,
        min: Double = 1, max: Double = 5, pending: Bool = false, baseline: Double? = nil, height: CGFloat = 64,
        tone: Tone = .tint, label: String? = nil,
        format: @escaping @Sendable (Double) -> String = { jsNumberString($0) }
    ) {
        self.values = values
        self.labels = labels
        self.longLabels = longLabels
        self.todayIndex = todayIndex
        self.min = min
        self.max = max
        self.pending = pending
        self.baseline = baseline
        self.height = height
        self.tone = tone
        self.label = label
        self.format = format
    }

    var body: some View {
        VStack(spacing: 6) {
            plot.frame(height: height)
            if let labels {
                DayLetters(labels, today: todayIndex ?? values.count - 1, role: .micro, tone: tone)
            }
        }
        .chartElement(words, graph: graph)
    }

    private var plot: some View {
        let geometry = MiniLineGeometry(
            values: values, todayIndex: todayIndex, min: min, max: max, pending: pending, baseline: baseline)
        let onTint = tone == .tint
        // On a card the newest score stands out; on a tile they are alike.
        let last = geometry.dots.filter { $0.isLast && !onTint }.map(\.point)
        let others = geometry.dots.filter { !$0.isLast || onTint }.map(\.point)
        return ZStack {
            if let y = geometry.baselineY {
                ChartLine(runs: [[ChartPoint(x: 0, y: y), ChartPoint(x: 100, y: y)]])
                    .stroke(tone.stub(trackerLabel), style: StrokeStyle(lineWidth: 1.5, dash: [3, 5]))
            }
            ChartLine(runs: geometry.runs)
                .stroke(
                    tone.bar(trackerLabel).opacity(tone == .solid ? 0.55 : 1),
                    style: StrokeStyle(lineWidth: onTint ? 3 : 2.5, lineCap: .round, lineJoin: .round))
            ChartDots(points: others, diameter: 9).fill(tone.bar(trackerLabel))
            ChartDots(points: last, diameter: 11)
                .fill(tone == .dark ? Palette.checkinInk : tone.bar(trackerLabel))
            if let today = geometry.pending {
                if onTint { ChartDots(points: [today], diameter: 13).fill(trackerLabel.palette.tint) }
                // 13 across its outside, the dashes inside that.
                let width = DashedOutlineGeometry.width, across = 13 - width
                let dashes = DashedOutlineGeometry.dashes(width: across, height: across, radius: across)
                ChartDots(points: [today], diameter: across)
                    .stroke(
                        tone == .dark ? Palette.iconDim : tone.bar(trackerLabel),
                        style: StrokeStyle(lineWidth: width, dash: dashes.map { CGFloat($0) }))
            }
        }
    }

    private var words: String {
        label ?? A11yText.barsText(
            values: values, labels: labels, longLabels: longLabels, today: todayIndex, pending: pending,
            zeroIsValue: true, format: format)
    }

    private var graph: ChartGraph {
        ChartGraph(
            summary: words, across: "Day",
            positions: .names(ChartGraph.dayNames(values.count, labels: labels, longLabels: longLabels)),
            points: values.enumerated().compactMap { i, v in v.map { .init(index: i, value: $0) } },
            range: ChartGraph.range(min, max), isLine: true, format: format)
    }
}

// MARK: - Points on a plot

/// Lines through points of the web's 0 to 100 plot, a run each, placed in the
/// view's own points so that a stroke keeps its width whatever the shape.
nonisolated struct ChartLine: Shape {
    let runs: [[ChartPoint]]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for run in runs where run.count > 1 { path.addLines(run.map { $0.placed(in: rect) }) }
        return path
    }
}

/// A circle at each point of the same plot, however wide the view is.
nonisolated struct ChartDots: Shape {
    let points: [ChartPoint]
    let diameter: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for point in points {
            let centre = point.placed(in: rect)
            path.addEllipse(in: CGRect(
                x: centre.x - diameter / 2, y: centre.y - diameter / 2, width: diameter, height: diameter))
        }
        return path
    }
}

extension ChartPoint {
    nonisolated func placed(in rect: CGRect) -> CGPoint {
        let point = placed(in: ChartSize(width: rect.width, height: rect.height))
        return CGPoint(x: rect.minX + point.x, y: rect.minY + point.y)
    }
}

#Preview("MiniLine") {
    let mood: [Double?] = [3, 4, 2, 3, 4, 4, nil]
    let letters = ["M", "T", "W", "T", "F", "S", "S"]
    VStack(spacing: Space.s4) {
        MiniLine(values: mood, labels: letters, pending: true, baseline: 3.3, height: 56)
            .padding().background(TrackerLabel.plum.palette.tint, in: .rounded(Radius.card))
        MiniLine(values: mood, labels: letters, pending: true, tone: .solid)
            .padding().background(TrackerLabel.plum.palette.solid, in: .rounded(Radius.card))
        MiniLine(values: mood, labels: letters, pending: true, height: 70, tone: .dark)
            .padding().background(Palette.checkinPage, in: .rounded(Radius.card))
    }
    .trackerLabel(.plum)
    .padding()
}

#Preview("MiniLine, dark, large text") {
    MiniLine(values: [4, 3, nil, 2, 3, 5, 4], labels: ["M", "T", "W", "T", "F", "S", "S"])
        .padding().background(TrackerLabel.kraft.palette.tint, in: .rounded(Radius.card))
        .trackerLabel(.kraft)
        .padding()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
