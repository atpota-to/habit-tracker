// Who is ahead in a challenge (docs/ios/port/10-design-system.md §9.10; the
// web's `Standings.jsx`; D13, and compact in DD1's rail). Your own row is on the
// tracker's tint.

import SwiftUI
import TrackerKit

struct Standings: View {
    struct Row: Identifiable {
        var id: String
        var rank: Int
        var name: String
        var initials: String?
        /// Ready to print: "47.6"; "" for a figure that couldn't be read.
        var value: String
        /// Read after this row's value, where the rows differ: "day", "days".
        var unit: String?
        /// How far along the leader's bar, 0 to 1; nil draws no bar.
        var fraction: Double?
        var isYou: Bool
        /// Opens their profile.
        var target: ActionTarget?

        init(
            id: String, rank: Int, name: String, initials: String? = nil, value: String, unit: String? = nil, fraction: Double?,
            isYou: Bool = false, target: ActionTarget? = nil
        ) {
            self.id = id
            self.rank = rank
            self.name = name
            self.initials = initials
            self.value = value
            self.unit = unit
            self.fraction = fraction
            self.isYou = isYou
            self.target = target
        }
    }

    private let rows: [Row]
    private let color: TrackerLabel?
    private let youLabel: String
    private let unit: String?
    private let compact: Bool
    private let label: String?

    /// - Parameters:
    ///   - unit: Read after each value; the sentence under the list prints it.
    ///   - compact: The top few in a rail: no faces, no bars.
    ///   - label: The list's name: "Standings, total km".
    init(
        rows: [Row], color: TrackerLabel?, youLabel: String = DesignStrings.you, unit: String? = nil, compact: Bool = false,
        label: String? = nil
    ) {
        self.rows = rows
        self.color = color
        self.youLabel = youLabel
        self.unit = unit
        self.compact = compact
        self.label = label
    }

    var body: some View {
        VStack(spacing: compact ? 2 : 0) {
            ForEach(rows) { row in
                if let target = row.target {
                    ActionLink(target: target) { drawing(row) }
                        .buttonStyle(StandingLinkStyle(radius: radius))
                        .modifier(StandingWords(row: row, name: name(row), unit: row.unit ?? unit))
                } else {
                    drawing(row)
                        // The row, not the words in it.
                        .contentShape(.accessibility, .rect)
                        .accessibilityElement(children: .ignore)
                        .modifier(StandingWords(row: row, name: name(row), unit: row.unit ?? unit))
                }
            }
        }
        .trackerLabel(color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label ?? ""))
    }

    private var radius: CGFloat { compact ? Radius.segment : Radius.field }

    private func name(_ row: Row) -> String { row.isYou ? youLabel : row.name }

    private func drawing(_ row: Row) -> some View {
        StandingRowDrawing(row: row, name: name(row), youLabel: youLabel, compact: compact, radius: radius)
    }
}

private struct StandingWords: ViewModifier {
    let row: Standings.Row
    let name: String
    let unit: String?

    func body(content: Content) -> some View {
        content
            .accessibilityLabel(Text(verbatim: A11yText.standingText(rank: row.rank, name: name, value: row.value, unit: unit)))
            // Voice Control finds it by the name it shows.
            .accessibilityInputLabels([Text(verbatim: name)])
            .accessibilityAddTraits(row.isYou ? .isSelected : [])
    }
}

private struct StandingRowDrawing: View {
    let row: Standings.Row
    let name: String
    let youLabel: String
    let compact: Bool
    let radius: CGFloat
    @Environment(\.trackerLabel) private var label
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .subheadline) private var rankWidth: CGFloat = 16
    @ScaledMetric(relativeTo: .subheadline) private var valueWidth: CGFloat = 62

    var body: some View {
        let l = label.palette
        let stacks = textSize.isAccessibilitySize
        HStack(spacing: 10) {
            Text(verbatim: String(row.rank)).type(.secondary, weight: .heavy)
                .foregroundStyle(row.isYou ? l.ink : Palette.dim)
                .fixedSize()
                .frame(minWidth: compact ? rankWidth - 2 : rankWidth, alignment: .leading)
            if !compact {
                Avatar(
                    name: name, initials: row.isYou ? youLabel : row.initials, size: .s32, tone: row.isYou ? .ink : .neutral)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: name).type(compact ? .secondary : .rowSm, weight: row.isYou ? .heavy : .bold)
                    // At the largest text sizes the value goes under the name.
                    .lineLimit(stacks ? nil : 1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                if stacks { value }
                if !compact, let fraction = row.fraction { StandingBar(fraction: fraction, isYou: row.isYou) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stacks {
                value.frame(minWidth: compact ? nil : valueWidth, alignment: .trailing)
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, stacks ? Space.s2 : 0)
        .frame(minHeight: compact ? (row.target == nil ? 40 : Size.target) : 56)
        .background(row.isYou ? l.tint : .clear, in: .rounded(radius))
    }

    private var value: some View {
        Text(verbatim: row.value).type(compact ? .secondary : .rowSm, weight: .heavy).fixedSize()
    }
}

private struct StandingBar: View {
    let fraction: Double
    let isYou: Bool
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let l = label.palette
        let shape: RoundedRectangle = .rounded(Radius.standingsBar)
        shape.fill(isYou ? Palette.surface : Palette.sunken)
            .frame(height: 6)
            .overlay {
                GeometryReader { box in
                    let bar = shape.fill(isYou ? l.solid : l.mid)
                    Group {
                        if isYou { bar.solidRing(in: shape) } else { bar }
                    }
                    .frame(width: box.size.width * min(max(fraction, 0), 1))
                }
            }
            .clipShape(shape)
    }
}

private struct StandingLinkStyle: ButtonStyle {
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(radius)
        configuration.label.contentShape(shape).pressState(configuration.isPressed, in: shape).foregroundStyle(Palette.ink)
    }
}

private let previewStandings: [Standings.Row] = [
    .init(id: "jb", rank: 1, name: "Jonas Berg", value: "58.3", fraction: 1),
    .init(id: "mo", rank: 2, name: "Mira Okafor", value: "52.0", fraction: 0.892, target: .perform {}),
    .init(id: "me", rank: 3, name: "Alex Rivera", value: "47.6", fraction: 0.816, isYou: true),
]

#Preview("Standings") {
    VStack(spacing: Space.s6) {
        Standings(rows: previewStandings, color: .brick, unit: "km", label: "Standings, total km")
        Standings(rows: previewStandings, color: .mustard, unit: "days", compact: true, label: "Top three")
    }
    .padding()
    .background(Palette.surface)
}

#Preview("Standings, dark, large text") {
    Standings(rows: previewStandings, color: .brick, unit: "km", label: "Standings, total km")
        .padding()
        .background(Palette.surface)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
