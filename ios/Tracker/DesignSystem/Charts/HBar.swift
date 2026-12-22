// A distribution in horizontal bars (docs/ios/port/10-design-system.md §9.8;
// the web's `charts/HBar.jsx`): one split bar on a tile (D5 "Reading"), or a
// row for each part with its figure (time by category, a journal's picks).

import SwiftUI
import TrackerKit

struct HBar: View {
    enum Layout {
        /// One bar, split by share.
        case stacked
        /// A bar for each part, against the largest.
        case rows
    }

    /// What it is drawn on.
    enum Tone {
        /// A tile's tint.
        case tint
        /// A page or a panel.
        case surface
    }

    private let model: HBarModel
    private let layout: Layout
    private let tone: Tone
    private let label: String?
    @Environment(\.trackerLabel) private var trackerLabel
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - total: What the shares are out of; the segments' sum, unless given.
    ///   - label: What the split bar says, "Fiction 58%, Articles 42%" when
    ///     `nil`; of the rows, whose words are read as they stand, their name.
    init(
        segments: [HBarSegment], layout: Layout = .stacked, total: Double? = nil, tone: Tone = .tint,
        label: String? = nil
    ) {
        model = HBarModel(segments: segments, total: total)
        self.layout = layout
        self.tone = tone
        self.label = label
    }

    var body: some View {
        switch layout {
        case .stacked: stacked
        case .rows:
            rows
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: label ?? ""))
                .preference(key: SpokenChart.Key.self, value: [SpokenChart(words: rowsWords, graph: graph(rowsWords))])
        }
    }

    // MARK: One bar

    private var stacked: some View {
        let words = label ?? A11yText.hbarText(segments: model.segments, total: model.total)
        return GeometryReader { bar in
            HStack(spacing: HBarModel.gap) {
                ForEach(Array(model.segmentWidths(in: bar.size.width).enumerated()), id: \.offset) { i, width in
                    Rectangle().fill(shade(i)).frame(width: width)
                }
            }
        }
        .frame(height: 12)
        .clipShape(.rounded(Radius.hBarStacked))
        .chartElement(words, graph: graph(words))
    }

    private func shade(_ i: Int) -> Color {
        let palette = trackerLabel.palette
        return switch HBarModel.shade(i) {
        case 0: tone == .surface ? palette.solid : palette.mark
        case 1: palette.mid
        default: palette.soft
        }
    }

    // MARK: Rows

    /// The rows as drawn, under one thing to read for each. Hidden as a whole:
    /// inside a `Grid` a cell's own `accessibilityHidden` doesn't hold (iOS
    /// 27.2), and its figure would be read twice.
    private var rows: some View {
        drawnRows
            .accessibilityHidden(true)
            .overlayPreferenceValue(HBarRowBounds.self) { rows in
                GeometryReader { box in
                    ForEach(Array(model.segments.enumerated()), id: \.offset) { i, segment in
                        if let row = rows[i].map({ box[$0] }) {
                            Color.clear
                                .frame(width: box.size.width, height: row.height)
                                .accessibilityElement()
                                .accessibilityLabel(Text(verbatim: "\(segment.title), \(Self.display(segment))"))
                                .offset(y: row.minY)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
    }

    @ViewBuilder private var drawnRows: some View {
        let parts = Array(zip(model.segments, model.rowFractions).enumerated())
        // Side by side, a large text would leave the bar no room.
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(parts, id: \.offset) { i, part in
                    VStack(alignment: .leading, spacing: Space.s1) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                            name(part.0)
                            Spacer(minLength: 0)
                            figure(part.0)
                        }
                        track(part.1)
                    }
                    .hBarRow(i)
                }
            }
        } else {
            Grid(horizontalSpacing: Space.s3, verticalSpacing: 10) {
                ForEach(parts, id: \.offset) { i, part in
                    GridRow {
                        name(part.0).hBarRow(i).gridColumnAlignment(.leading)
                        track(part.1).frame(minWidth: 40)
                        figure(part.0).gridColumnAlignment(.trailing)
                    }
                }
            }
        }
    }

    private func name(_ segment: HBarSegment) -> some View {
        Text(verbatim: segment.title).type(.secondary, weight: .bold)
            .foregroundStyle(ink)
            .layoutPriority(1)
    }

    private func figure(_ segment: HBarSegment) -> some View {
        Text(verbatim: Self.display(segment)).type(.secondary, weight: .heavy)
            .foregroundStyle(ink)
            .multilineTextAlignment(.trailing)
            .layoutPriority(1)
    }

    private var ink: AnyShapeStyle {
        tone == .tint ? AnyShapeStyle(trackerLabel.palette.inkDeep) : AnyShapeStyle(.foreground)
    }

    private func track(_ fraction: Double) -> some View {
        let fill = BarFill(fraction: fraction, radius: Radius.hBarRow, least: HBarModel.minimumWidth)
        return Color.clear.frame(height: 10)
            .background(
                tone == .surface ? Palette.fill : trackerLabel.palette.soft, in: .rounded(Radius.hBarRow))
            .overlay {
                if tone == .surface {
                    fill.fill(trackerLabel.palette.solid).solidRing(in: fill)
                } else {
                    fill.fill(trackerLabel.palette.mark)
                }
            }
    }

    // MARK: Words

    private nonisolated static func display(_ segment: HBarSegment) -> String {
        segment.display ?? jsNumberString(segment.value)
    }

    private var rowsWords: String {
        let parts = model.segments.map { "\($0.title) \(Self.display($0))" }.joined(separator: ", ")
        return [label, parts].compactMap { $0 }.joined(separator: ": ")
    }

    private func graph(_ words: String) -> ChartGraph {
        let segments = model.segments
        let titles = segments.map(\.title)
        return ChartGraph(
            summary: words, across: "Part",
            positions: .names(Set(titles).count == titles.count ? titles : titles.indices.map { "Part \($0 + 1)" }),
            points: segments.enumerated().map { i, segment in
                .init(index: i, value: segment.value.isNaN ? 0 : segment.value, words: Self.display(segment))
            },
            range: ChartGraph.range(0, segments.map(\.value).max() ?? 0), isLine: false,
            // A part's figure as it is written ("2h 25m"), where the axis asks
            // about one.
            format: { value in segments.first { $0.value == value }.map(Self.display) ?? jsNumberString(value) })
    }
}

/// Where each row stands, by its place in the list.
nonisolated private struct HBarRowBounds: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    fileprivate func hBarRow(_ i: Int) -> some View {
        anchorPreference(key: HBarRowBounds.self, value: .bounds) { [i: $0] }
    }
}

#Preview("HBar") {
    let kinds: [HBarSegment] = [
        .init(title: "Fiction", value: 145, display: "2h 25m"),
        .init(title: "Non-fiction", value: 68, display: "1h 08m"),
        .init(title: "Articles", value: 37, display: "37m"),
    ]
    VStack(spacing: Space.s6) {
        HBar(segments: kinds)
            .padding().background(TrackerLabel.mustard.palette.tint, in: .rounded(Radius.card))
        HBar(segments: kinds, layout: .rows)
            .padding().background(TrackerLabel.mustard.palette.tint, in: .rounded(Radius.card))
        HBar(segments: kinds, layout: .rows, tone: .surface, label: "Reading this week by kind")
    }
    .trackerLabel(.mustard)
    .padding()
}

#Preview("HBar, dark, large text") {
    HBar(
        segments: [.init(title: "Fiction", value: 145, display: "2h 25m"), .init(title: "Articles", value: 37)],
        layout: .rows, tone: .surface)
        .trackerLabel(.plum)
        .padding()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
