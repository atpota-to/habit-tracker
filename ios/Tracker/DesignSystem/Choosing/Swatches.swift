// The seven colours a tracker takes (docs/ios/port/10-design-system.md §9.4;
// the web's `Swatches.jsx`).

import SwiftUI
import TrackerKit

/// What the swatches sit on, which shows in the gap inside the chosen one's
/// ring.
nonisolated enum SwatchSurface: Sendable, CaseIterable {
    case page, canvas, surface, sunken

    var color: Color {
        switch self {
        case .page: Palette.page
        case .canvas: Palette.canvas
        case .surface: Palette.surface
        case .sunken: Palette.sunken
        }
    }
}

struct Swatches: View {
    private let selection: TrackerLabel
    private let onChange: (TrackerLabel) -> Void
    private let label: String
    private let options: [TrackerLabel]
    private let names: [TrackerLabel: String]
    private let surface: SwatchSurface
    private let spread: Bool
    @State private var choices = 0
    @Environment(\.layoutMode) private var layout

    /// - Parameters:
    ///   - onChange: Called with another colour; a press on the chosen one does
    ///     nothing.
    ///   - names: Another word for a colour than its own.
    ///   - spread: On a phone, spaced across the row; `false` packs them to the
    ///     left, as an iPad always does.
    init(
        selection: TrackerLabel, onChange: @escaping (TrackerLabel) -> Void, label: String = DesignStrings.swatches,
        options: [TrackerLabel] = TrackerLabel.allCases, names: [TrackerLabel: String] = [:],
        surface: SwatchSurface = .page, spread: Bool = true
    ) {
        self.selection = selection
        self.onChange = onChange
        self.label = label
        self.options = options
        self.names = names
        self.surface = surface
        self.spread = spread
    }

    var body: some View {
        SwatchLayout(gap: 10, spreads: spread && layout == .phone) {
            ForEach(options, id: \.self) { swatch($0) }
        }
        .rovingChoice(count: options.count, selected: options.firstIndex(of: selection), choose: { choose(options[$0]) })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
        .haptic(.select, trigger: choices)
    }

    private func swatch(_ id: TrackerLabel) -> some View {
        let isChosen = id == selection
        let name = names[id] ?? id.displayName
        return Button { choose(id) } label: { Text(verbatim: name) }
            .buttonStyle(SwatchStyle(isChosen: isChosen, gap: surface.color))
            .trackerLabel(id)
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            // The name for a pointer, not said again as a hint.
            .help(Text(verbatim: name))
            .accessibilityHint(Text(verbatim: ""))
            // The chosen one's ring lies over its neighbour, not under.
            .zIndex(isChosen ? 1 : 0)
    }

    private func choose(_ id: TrackerLabel) {
        guard id != selection else { return }
        choices += 1
        onChange(id)
    }
}

private struct SwatchStyle: ButtonStyle {
    let isChosen: Bool
    let gap: Color

    func makeBody(configuration: Configuration) -> some View {
        SwatchDrawing(isChosen: isChosen, gap: gap, isPressed: configuration.isPressed)
    }
}

private struct SwatchDrawing: View {
    let isChosen: Bool
    let gap: Color
    let isPressed: Bool
    @Environment(\.trackerLabel) private var label
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Circle().fill(label.palette.solid)
            .solidRing(in: .circle)
            .outerRing(isChosen ? gap : .clear, width: 3, in: .circle)
            .outerRing(isChosen ? Palette.ink : .clear, width: 2, gap: 3, in: .circle)
            .frame(width: Size.swatch, height: Size.swatch)
            .contentShape(.circle)
            .pressState(isPressed, in: .circle)
            .foregroundStyle(label.palette.onSolid)
            .opacity(isEnabled ? 1 : 0.55)
    }
}

/// Circles of one size: spaced across the row, or packed to its start. Those
/// that don't fit go to the next row, in the columns of the first.
nonisolated struct SwatchLayout: Layout {
    var gap: CGFloat
    var spreads: Bool
    /// The least room between two across a spread row.
    var least: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        let grid = grid(count: subviews.count, side: size.width, offered: proposal.width)
        let rows = CGFloat(grid.rows)
        return CGSize(width: grid.width, height: rows * size.height + max(rows - 1, 0) * gap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        let grid = grid(count: subviews.count, side: size.width, offered: bounds.width)
        for (i, subview) in subviews.enumerated() {
            let (row, column) = i.quotientAndRemainder(dividingBy: grid.columns)
            subview.place(
                at: CGPoint(
                    x: bounds.minX + CGFloat(column) * grid.pitch, y: bounds.minY + CGFloat(row) * (size.height + gap)),
                proposal: ProposedViewSize(size))
        }
    }

    struct Grid: Equatable {
        var columns: Int
        var rows: Int
        /// From one's leading edge to the next's.
        var pitch: CGFloat
        var width: CGFloat
    }

    func grid(count: Int, side: CGFloat, offered: CGFloat?) -> Grid {
        guard count > 0 else { return Grid(columns: 1, rows: 0, pitch: 0, width: 0) }
        let between = spreads ? least : gap
        guard let offered, offered.isFinite, side + between > 0 else {
            return Grid(columns: count, rows: 1, pitch: side + gap, width: CGFloat(count) * (side + gap) - gap)
        }
        let columns = min(max(Int(((offered + between) / (side + between) + 0.0001).rounded(.down)), 1), count)
        let rows = (count + columns - 1) / columns
        let pitch = spreads && columns > 1 ? (offered - side) / CGFloat(columns - 1) : side + gap
        return Grid(
            columns: columns, rows: rows, pitch: pitch,
            width: spreads ? offered : CGFloat(columns) * pitch - gap)
    }
}

#Preview("Swatches") {
    @Previewable @State var color = TrackerLabel.brick
    VStack(spacing: 0) {
        Swatches(selection: color, onChange: { color = $0 })
            .padding()
            .background(Palette.page)
        Swatches(selection: color, onChange: { color = $0 }, surface: .canvas)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.canvas)
            .environment(\.layoutMode, .desktop)
        Swatches(selection: .mustard, onChange: { _ in })
            .padding()
            .frame(width: 220)
            .background(Palette.page)
    }
}
