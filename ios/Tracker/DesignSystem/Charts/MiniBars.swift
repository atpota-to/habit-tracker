// A week of amounts as bars (docs/ios/port/10-design-system.md §9.8; the web's
// `charts/MiniBars.jsx`). Artboards D5 and DD3, "Run".

import SwiftUI
import TrackerKit

struct MiniBars: View {
    /// Today's bar while its amount is still to come: none, half the height, or
    /// the amount left.
    typealias Pending = MiniBarsGeometry.Pending
    typealias Tone = WeekChartTone

    private let values: [Double?]
    private let labels: [String]?
    private let longLabels: [String]?
    private let todayIndex: Int?
    private let pending: Pending
    private let max: Double?
    private let height: CGFloat
    private let fill: Bool
    private let tone: Tone
    private let label: String?
    private let format: @Sendable (Double) -> String
    @Environment(\.trackerLabel) private var trackerLabel

    /// - Parameters:
    ///   - values: An amount a day; `nil` or 0 is a day with nothing.
    ///   - labels: The letters under the bars.
    ///   - longLabels: The days' names, for the composed sentence.
    ///   - todayIndex: Which day is today; the last, unless given.
    ///   - max: The least the tallest bar stands for: a daily target.
    ///   - height: The bars' height, without the letters.
    ///   - fill: Grows to the height it is offered, `height` at the least.
    ///   - label: What it says; composed from the days when `nil`.
    ///   - format: How a day's amount reads in the composed sentence.
    init(
        values: [Double?], labels: [String]? = nil, longLabels: [String]? = nil, todayIndex: Int? = nil,
        pending: Pending = Pending.none, max: Double? = nil, height: CGFloat = 56, fill: Bool = false, tone: Tone = .tint,
        label: String? = nil, format: @escaping @Sendable (Double) -> String = { jsNumberString($0) }
    ) {
        self.values = values
        self.labels = labels
        self.longLabels = longLabels
        self.todayIndex = todayIndex
        self.pending = pending
        self.max = max
        self.height = height
        self.fill = fill
        self.tone = tone
        self.label = label
        self.format = format
    }

    var body: some View {
        VStack(spacing: 6) {
            if fill {
                GeometryReader { bars(geometry($0.size.height)) }
                    .frame(minHeight: height, maxHeight: .infinity)
            } else {
                bars(geometry(height)).frame(height: height, alignment: .bottom)
            }
            if let labels {
                DayLetters(labels, today: todayIndex ?? values.count - 1, role: .nano, spacing: Self.gap, tone: tone)
            }
        }
        .chartElement(words, graph: graph)
    }

    private static let gap: CGFloat = 5

    private func geometry(_ height: CGFloat) -> MiniBarsGeometry {
        MiniBarsGeometry(values: values, todayIndex: todayIndex, pending: pending, max: max, height: height)
    }

    private func bars(_ geometry: MiniBarsGeometry) -> some View {
        HStack(alignment: .bottom, spacing: Self.gap) {
            ForEach(Array(geometry.bars.enumerated()), id: \.offset) { _, bar in
                drawing(bar).frame(height: bar.height)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder private func drawing(_ bar: MiniBarsGeometry.Bar) -> some View {
        switch bar {
        case .value: RoundedRectangle.rounded(Radius.miniBar).fill(tone.bar(trackerLabel))
        case .empty: RoundedRectangle.rounded(Radius.miniBarStub).fill(tone.stub(trackerLabel))
        case .pending: Color.clear.dashedOutline(tone.bar(trackerLabel), in: .rounded(Radius.miniBar))
        }
    }

    private var words: String {
        label ?? A11yText.barsText(
            values: values, labels: labels, longLabels: longLabels, today: todayIndex, pending: pending.isPending,
            format: format)
    }

    private var graph: ChartGraph {
        let geometry = geometry(height)
        return ChartGraph(
            summary: words, across: "Day",
            positions: .names(ChartGraph.dayNames(values.count, labels: labels, longLabels: longLabels)),
            // A day still to come has no tone; a day with nothing has the lowest.
            points: zip(values, geometry.bars).enumerated().compactMap { i, day in
                switch day.1 {
                case .value: .init(index: i, value: day.0 ?? 0)
                case .empty: .init(index: i, value: 0)
                case .pending: nil
                }
            },
            range: ChartGraph.range(0, geometry.top), isLine: false, format: format)
    }
}

// MARK: - What the two weekly charts share

/// What a week's chart is drawn on.
nonisolated enum WeekChartTone: Sendable {
    /// A tile's tint.
    case tint
    /// A check-in card.
    case solid
    /// The check-in's dark page.
    case dark

    func bar(_ label: TrackerLabel) -> Color {
        switch self {
        case .tint: label.palette.mark
        case .solid: label.palette.onSolid
        case .dark: label.palette.bright
        }
    }

    /// An empty day's stub, the average's line.
    func stub(_ label: TrackerLabel) -> Color {
        switch self {
        case .tint: label.palette.soft
        case .solid: label.palette.onSolid.opacity(0.35)
        case .dark: Palette.checkinTrack
        }
    }

    func letter(_ label: TrackerLabel, today: Bool) -> Color {
        switch self {
        case .tint: today ? Palette.ink : label.palette.ink
        case .solid: today ? label.palette.onSolid : label.palette.onSolidDim
        case .dark: today ? Palette.checkinInk : Palette.checkinFaint
        }
    }
}

/// The days under a week's chart, one to a column.
struct DayLetters: View {
    private let labels: [String]
    private let today: Int
    private let role: TypeRole
    private let spacing: CGFloat
    private let tone: WeekChartTone
    @Environment(\.trackerLabel) private var label

    init(_ labels: [String], today: Int, role: TypeRole, spacing: CGFloat = 0, tone: WeekChartTone) {
        self.labels = labels
        self.today = today
        self.role = role
        self.spacing = spacing
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, letter in
                Text(verbatim: letter)
                    .type(role)
                    .foregroundStyle(tone.letter(label, today: i == today))
                    // "Today" may reach past its column; it is never cut.
                    .fixedSize()
                    .frame(minWidth: 0, maxWidth: .infinity)
            }
        }
        // A column is a seventh of a tile: past here a letter would meet its
        // neighbour, as the bars over it don't grow. The chart's words do.
        .dynamicTypeSize(...DynamicTypeSize.largestForFigures)
    }
}

#Preview("MiniBars") {
    let week: [Double?] = [nil, nil, nil, 8, nil, 6.1, nil]
    let letters = ["M", "T", "W", "T", "F", "S", "S"]
    VStack(spacing: Space.s4) {
        MiniBars(values: week, labels: letters, pending: .amount(5.9), height: 72)
            .padding().background(TrackerLabel.brick.palette.tint, in: .rounded(Radius.card))
        MiniBars(values: week, labels: letters, pending: .half, tone: .solid)
            .padding().background(TrackerLabel.brick.palette.solid, in: .rounded(Radius.card))
        MiniBars(values: week, labels: letters, pending: .half, tone: .dark)
            .padding().background(Palette.checkinPage, in: .rounded(Radius.card))
    }
    .trackerLabel(.brick)
    .padding()
}

#Preview("MiniBars, dark, large text") {
    MiniBars(values: [8, 7, 8, 6, 8, 8, 5], labels: ["M", "T", "W", "T", "F", "S", "S"], max: 8)
        .padding().background(TrackerLabel.slate.palette.tint, in: .rounded(Radius.card))
        .trackerLabel(.slate)
        .padding()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
