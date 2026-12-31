// A measurement as one plain line, no dots (docs/ios/port/10-design-system.md
// §9.8; the web's `charts/TrendLine.jsx`). Artboard DD3, "Weight".

import SwiftUI
import TrackerKit

struct TrendLine: View {
    /// What the line is drawn on.
    enum Tone {
        /// A tile's tint.
        case tint
        /// A tracker's solid.
        case solid
        /// A page or a panel.
        case surface
    }

    private let values: [Double?]
    private let min: Double?
    private let max: Double?
    private let height: CGFloat
    private let tone: Tone
    private let label: String?
    private let format: @Sendable (Double) -> String
    @Environment(\.trackerLabel) private var trackerLabel

    /// - Parameters:
    ///   - values: In order. The line passes over a `nil`, whose place stays
    ///     empty.
    ///   - min: The bottom of the plot; the lowest value, unless given.
    ///   - max: The top; the highest value, unless given.
    init(
        values: [Double?], min: Double? = nil, max: Double? = nil, height: CGFloat = 34, tone: Tone = .tint,
        label: String? = nil, format: @escaping @Sendable (Double) -> String = { jsNumberString($0) }
    ) {
        self.values = values
        self.min = min
        self.max = max
        self.height = height
        self.tone = tone
        self.label = label
        self.format = format
    }

    var body: some View {
        let geometry = TrendLineGeometry(values: values, min: min, max: max)
        ChartLine(runs: geometry.hasLine ? [geometry.points] : [])
            .stroke(
                tone == .solid ? trackerLabel.palette.onSolid : trackerLabel.palette.mark,
                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .frame(height: height)
            .chartElement(words, graph: graph)
    }

    private var words: String { label ?? A11yText.trendText(values: values, format: format) }

    private var graph: ChartGraph? {
        let known = values.compactMap { $0 }
        guard let lowest = known.min(), let highest = known.max() else { return nil }
        return ChartGraph(
            summary: words, across: "Entry", positions: .count(values.count),
            points: values.enumerated().compactMap { i, v in v.map { .init(index: i, value: $0) } },
            range: ChartGraph.range(Swift.min(min ?? lowest, lowest), Swift.max(max ?? highest, highest)),
            isLine: true, format: format)
    }
}

#Preview("TrendLine") {
    let weight: [Double?] = [72, 71.9, 72, 71.8, 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.5, 71.4]
    VStack(spacing: Space.s4) {
        TrendLine(values: weight)
            .padding().background(TrackerLabel.grey.palette.tint, in: .rounded(Radius.card))
        TrendLine(values: weight, tone: .solid)
            .padding().background(TrackerLabel.grey.palette.solid, in: .rounded(Radius.card))
        TrendLine(values: [61, 60, nil, 59, 60, 58, 59, 58], height: 48, tone: .surface).trackerLabel(.slate)
    }
    .trackerLabel(.grey)
    .padding()
}

#Preview("TrendLine, dark") {
    TrendLine(values: [72, 71.9, 72, 71.8, 71.4], tone: .surface).padding().preferredColorScheme(.dark)
}
