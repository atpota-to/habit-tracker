// What a chart says to someone who can't see it (docs/ios/port/
// 10-design-system.md §9.8, §13): one sentence, and the numbers behind it for
// VoiceOver's Audio Graph. The sentences are TrackerKit's `A11yText`.

import Accessibility
import SwiftUI
import TrackerKit

/// A chart's numbers as VoiceOver plays them: a tone for each point, higher
/// for more.
nonisolated struct ChartGraph: Sendable {
    struct Point: Hashable, Sendable {
        /// Where it stands along the chart, counted from 0.
        var index: Int
        var value: Double
        /// What it reads, where the axis's words aren't enough.
        var words: String?
    }

    /// What the horizontal positions are called.
    enum Positions: Hashable, Sendable {
        /// A name each: the days of a week, a distribution's parts.
        case names([String])
        /// So many of the same thing, counted from 1: a month's weighings.
        case count(Int)
    }

    var summary: String
    /// The axes' titles.
    var across: String
    var up = "Value"
    var positions: Positions
    var points: [Point]
    var range: ClosedRange<Double>
    /// One line through the points, rather than a mark each.
    var isLine: Bool
    var format: @Sendable (Double) -> String

    /// A week, or any run of days. Two days called "T" would be one to an
    /// axis, so days without names of their own are numbered.
    static func dayNames(_ count: Int, labels: [String]?, longLabels: [String]?) -> [String] {
        let numbered = (0..<count).map { "Day \($0 + 1)" }
        let named = (0..<count).map { i in
            [longLabels, labels].compactMap { $0 }.first { $0.indices.contains(i) }?[i] ?? numbered[i]
        }
        return Set(named).count == count ? named : numbered
    }

    /// A range that holds something even when every value is the same.
    static func range(_ lower: Double, _ upper: Double) -> ClosedRange<Double> {
        guard lower.isFinite, upper.isFinite else { return 0...1 }
        return lower < upper ? lower...upper : lower...(lower + 1)
    }
}

// Built outside the main actor: VoiceOver calls `valueDescriptionProvider`
// when it likes (00 §6.4, no. 16).
extension ChartGraph: AXChartDescriptorRepresentable {
    nonisolated func makeChartDescriptor() -> AXChartDescriptor {
        let axis: any AXDataAxisDescriptor
        switch positions {
        case .names(let names): axis = AXCategoricalDataAxisDescriptor(title: across, categoryOrder: names)
        case .count(let n):
            axis = AXNumericDataAxisDescriptor(
                title: across, range: Self.range(1, Double(n)), gridlinePositions: [],
                valueDescriptionProvider: { jsNumberString($0.rounded()) })
        }
        let format = format
        return AXChartDescriptor(
            title: nil, summary: summary, xAxis: axis,
            yAxis: AXNumericDataAxisDescriptor(
                title: up, range: range, gridlinePositions: [], valueDescriptionProvider: { format($0) }),
            series: [AXDataSeriesDescriptor(name: up, isContinuous: isLine, dataPoints: points.map(dataPoint))])
    }

    nonisolated func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        let new = makeChartDescriptor()
        descriptor.summary = new.summary
        descriptor.xAxis = new.xAxis
        descriptor.yAxis = new.yAxis
        descriptor.series = new.series
    }

    private nonisolated func dataPoint(_ point: Point) -> AXDataPoint {
        switch positions {
        case .names(let names):
            AXDataPoint(
                x: names.indices.contains(point.index) ? names[point.index] : "", y: point.value, label: point.words)
        case .count: AXDataPoint(x: Double(point.index + 1), y: point.value, label: point.words)
        }
    }
}

// MARK: - One element

/// What a chart inside a tile says. The tile is one element, which reads its
/// chart's words after its own figures and keeps its Audio Graph.
nonisolated struct SpokenChart: Sendable {
    var words: String
    var graph: ChartGraph?

    struct Key: PreferenceKey {
        static let defaultValue: [SpokenChart] = []
        static func reduce(value: inout [SpokenChart], nextValue: () -> [SpokenChart]) { value += nextValue() }
    }
}

extension View {
    /// Makes a drawing one element that says `words`, an image to VoiceOver as
    /// the web's `role="img"` is, with its Audio Graph when it has numbers.
    func chartElement(_ words: String, graph: ChartGraph? = nil) -> some View {
        spokenElement(words, graph: graph).accessibilityAddTraits(.isImage)
    }

    /// Makes several words one element, which a tile round it reads as its own.
    func spokenElement(_ words: String, graph: ChartGraph? = nil) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: words))
            .chartGraph(graph)
            .preference(key: SpokenChart.Key.self, value: [SpokenChart(words: words, graph: graph)])
    }

    /// The Audio Graph alone.
    @ViewBuilder func chartGraph(_ graph: ChartGraph?) -> some View {
        if let graph { accessibilityChartDescriptor(graph) } else { self }
    }
}
