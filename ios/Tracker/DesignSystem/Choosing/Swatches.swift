// The seven colours a tracker takes, or six and a last circle that opens any
// colour (web D-36) (docs/ios/port/10-design-system.md §9.4; the web's
// `Swatches.jsx`).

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

/// A last circle beside the swatches, ringed with the spectrum, that opens a
/// wider choice: a button, never one of the choices the arrows move through.
struct SwatchMore {
    /// The colour its disc wears, with the ring of the chosen one, while the
    /// value is none of the swatches; `nil` draws the surface under a plus.
    var chosen: TrackerLabel?
    /// Its name: "Any colour", "Any colour, #C2267A chosen".
    var label: String
    var onOpen: () -> Void
}

struct Swatches: View {
    private let selection: TrackerLabel?
    private let onChange: (TrackerLabel) -> Void
    private let label: String
    private let options: [TrackerLabel]
    private let names: [TrackerLabel: String]
    private let surface: SwatchSurface
    private let spread: Bool
    private let more: SwatchMore?
    @State private var choices = 0
    @Environment(\.layoutMode) private var layout

    /// - Parameters:
    ///   - selection: The chosen one; `nil` while the colour is none of
    ///     `options`.
    ///   - onChange: Called with another colour; a press on the chosen one does
    ///     nothing.
    ///   - names: Another word for a colour than its own.
    ///   - spread: On a phone, spaced across the row; `false` packs them to the
    ///     left, as an iPad always does.
    ///   - more: A last circle that opens a wider choice.
    init(
        selection: TrackerLabel?, onChange: @escaping (TrackerLabel) -> Void, label: String = DesignStrings.swatches,
        options: [TrackerLabel] = TrackerLabel.allCases, names: [TrackerLabel: String] = [:],
        surface: SwatchSurface = .page, spread: Bool = true, more: SwatchMore? = nil
    ) {
        self.selection = selection
        self.onChange = onChange
        self.label = label
        self.options = options
        self.names = names
        self.surface = surface
        self.spread = spread
        self.more = more
    }

    var body: some View {
        SwatchLayout(gap: 10, spreads: spread && layout == .phone) {
            ForEach(options, id: \.self) { swatch($0) }
            if let more { moreButton(more) }
        }
        .rovingChoice(
            count: options.count, selected: selection.flatMap { options.firstIndex(of: $0) }, choose: { choose(options[$0]) })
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

    private func moreButton(_ more: SwatchMore) -> some View {
        Button(action: more.onOpen) { Text(verbatim: more.label) }
            .buttonStyle(SwatchMoreStyle(chosen: more.chosen, gap: surface.color))
            .accessibilityLabel(Text(verbatim: more.label))
            .accessibilityAddTraits(more.chosen == nil ? [] : .isSelected)
            .help(Text(verbatim: DesignStrings.anyColour))
            .accessibilityHint(Text(verbatim: ""))
            .zIndex(more.chosen == nil ? 0 : 1)
    }

    private func choose(_ id: TrackerLabel) {
        guard id != selection else { return }
        choices += 1
        onChange(id)
    }
}

private struct SwatchMoreStyle: ButtonStyle {
    let chosen: TrackerLabel?
    let gap: Color

    func makeBody(configuration: Configuration) -> some View {
        SwatchMoreDrawing(chosen: chosen, gap: gap, isPressed: configuration.isPressed)
    }
}

/// The spectrum as a ring: a disc of the surface under a plus, or, wearing a
/// colour, its solid inside a 2-point gap, with the chosen one's ring.
private struct SwatchMoreDrawing: View {
    let chosen: TrackerLabel?
    let gap: Color
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Circle().fill(AngularGradient(colors: Palette.spectrum, center: .center, angle: .degrees(-90)))
            .overlay { disc }
            .outerRing(chosen == nil ? .clear : gap, width: 3, in: .circle)
            .outerRing(chosen == nil ? .clear : Palette.ink, width: 2, gap: 3, in: .circle)
            .frame(width: Size.swatch, height: Size.swatch)
            .contentShape(.circle)
            .pressState(isPressed, in: .circle)
            .opacity(isEnabled ? 1 : 0.55)
    }

    @ViewBuilder private var disc: some View {
        if let chosen {
            Circle().fill(chosen.palette.solid)
                .solidRing(in: .circle)
                .outerRing(gap, width: 2, in: .circle)
                .frame(width: 28, height: 28)
                .trackerLabel(chosen)
        } else {
            ConceptIconView(.plus, size: 16, scales: false)
                .foregroundStyle(Palette.ink)
                .frame(width: 32, height: 32)
                .background(gap, in: .circle)
        }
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
        // Six and Any colour: nothing of its own chosen, then a colour of its own.
        Swatches(
            selection: color == .grey ? nil : color, onChange: { color = $0 }, options: ColourPickerWords.six,
            more: SwatchMore(chosen: color == .grey ? .grey : nil, label: ColourPickerWords.more(color), onOpen: { color = .grey }))
            .padding()
            .background(Palette.page)
        Swatches(
            selection: nil, onChange: { color = $0 }, options: ColourPickerWords.six,
            more: SwatchMore(chosen: TrackerLabel.custom("#C2267A"), label: "Any colour, #C2267A chosen", onOpen: {}))
            .padding()
            .background(Palette.page)
    }
}
