// Choice cards under one question (docs/ios/port/10-design-system.md §9.4; the
// web's `ChoiceCard.jsx#ChoiceGroup`).

import SwiftUI
import TrackerKit

nonisolated enum ChoiceArrangement: Sendable {
    case stack
    /// Tiles, as many to a row as fit.
    case grid
}

struct ChoiceGroup<Cards: View>: View {
    private let legend: String
    private let hideLegend: Bool
    private let hint: String?
    private let layout: ChoiceArrangement
    private let set: ChoiceSet?
    private let cards: Cards

    /// Each card says whether it is chosen, and what a press does.
    /// - Parameters:
    ///   - legend: The question. VoiceOver reads it even where `hideLegend`
    ///     keeps it off the screen, because a title there already asks it.
    ///   - hint: A line under them all.
    init(
        legend: String, hideLegend: Bool = false, hint: String? = nil, layout: ChoiceArrangement = .stack,
        @ViewBuilder cards: () -> Cards
    ) {
        self.init(legend, hideLegend, hint, layout, nil, cards())
    }

    /// One of them, chosen by the cards' `value`.
    init<Value: Hashable>(
        legend: String, hideLegend: Bool = false, hint: String? = nil, layout: ChoiceArrangement = .stack,
        selection: Binding<Value>, @ViewBuilder cards: () -> Cards
    ) {
        let set = ChoiceSet(type: .radio, chosen: [AnyHashable(selection.wrappedValue)]) { value in
            guard let value = value.base as? Value, value != selection.wrappedValue else { return }
            selection.wrappedValue = value
        }
        self.init(legend, hideLegend, hint, layout, set, cards())
    }

    /// One of them, or none yet. The cards' `value` is what is chosen, never an
    /// optional of it, which would not equal it.
    init<Value: Hashable>(
        legend: String, hideLegend: Bool = false, hint: String? = nil, layout: ChoiceArrangement = .stack,
        selection: Binding<Value?>, @ViewBuilder cards: () -> Cards
    ) {
        let set = ChoiceSet(type: .radio, chosen: Set(selection.wrappedValue.map { [AnyHashable($0)] } ?? [])) { value in
            guard let value = value.base as? Value, value != selection.wrappedValue else { return }
            selection.wrappedValue = value
        }
        self.init(legend, hideLegend, hint, layout, set, cards())
    }

    /// Any number of them, chosen by the cards' `value`.
    init<Value: Hashable>(
        legend: String, hideLegend: Bool = false, hint: String? = nil, layout: ChoiceArrangement = .stack,
        selection: Binding<Set<Value>>, @ViewBuilder cards: () -> Cards
    ) {
        let set = ChoiceSet(type: .checkbox, chosen: Set(selection.wrappedValue.map { AnyHashable($0) })) { value in
            guard let value = value.base as? Value else { return }
            selection.wrappedValue.formSymmetricDifference([value])
        }
        self.init(legend, hideLegend, hint, layout, set, cards())
    }

    private init(
        _ legend: String, _ hideLegend: Bool, _ hint: String?, _ layout: ChoiceArrangement, _ set: ChoiceSet?,
        _ cards: Cards
    ) {
        self.legend = legend
        self.hideLegend = hideLegend
        self.hint = hint
        self.layout = layout
        self.set = set
        self.cards = cards
    }

    var body: some View {
        ChoiceFieldset(legend: legend, hideLegend: hideLegend, hint: hint) {
            switch layout {
            case .stack: VStack(spacing: Space.s2) { cards }
            case .grid: ChoiceGrid { cards }
            }
        }
        .environment(\.choiceSet, set)
    }
}

/// Tiles in equal columns, one of them at the largest text: for a group that
/// has tiles and then a wide card, which puts this in a `ChoiceGroup` itself.
struct ChoiceGrid<Tiles: View>: View {
    private let tiles: Tiles
    @ScaledMetric(relativeTo: .callout) private var column: CGFloat = 150
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.leastChoiceColumns) private var least

    init(@ViewBuilder tiles: () -> Tiles) { self.tiles = tiles() }

    var body: some View {
        let isLarge = textSize.isAccessibilitySize
        BoardLayout(columns: .fitting(isLarge ? column : 150, least: isLarge ? 1 : least), gap: 10) { tiles }
            .environment(\.isInChoiceGrid, true)
    }
}

/// A question over what answers it, with its hint under: what a choice group, a
/// checkbox list and the chips share.
struct ChoiceFieldset<Content: View>: View {
    let legend: String
    let hideLegend: Bool
    let hint: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !hideLegend {
                Text(verbatim: legend)
                    .type(.secondary, weight: .heavy)
                    .padding(.horizontal, Space.s1)
                    .padding(.bottom, Space.s2)
                    .accessibilityHidden(true)
            }
            content
            if let hint {
                Text(verbatim: hint)
                    .type(.caption)
                    .foregroundStyle(Palette.dim)
                    .padding(.horizontal, Space.s1)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: legend))
    }
}

/// What a managed group tells its cards.
struct ChoiceSet {
    var type: ChoiceType
    var chosen: Set<AnyHashable>
    var press: (AnyHashable) -> Void
}

extension EnvironmentValues {
    @Entry var choiceSet: ChoiceSet? = nil
    /// Whether a tile stands in a grid of them.
    @Entry var isInChoiceGrid = false
    /// The columns a `ChoiceGrid` keeps where its tiles would like more room
    /// than there is: New tracker's kinds are three across on iPad.
    @Entry var leastChoiceColumns = 1
}

#Preview("ChoiceGroup") {
    @Previewable @State var who = "unlisted"
    @Previewable @State var kinds: Set<String> = ["count"]
    ScrollView {
        VStack(spacing: Space.s6) {
            ChoiceGroup(legend: "Who can see it", selection: $who) {
                ChoiceCard(value: "public", title: "Public", description: "On your profile and in the feed.")
                ChoiceCard(
                    value: "unlisted", title: "Off your profile", description: "Kept out of the feed.",
                    badge: "Default")
            }
            ChoiceGroup(legend: "Kinds", hint: "Any number of them.", layout: .grid, selection: $kinds) {
                ChoiceCard(value: "yesno", layout: .tile, title: "Yes or no", description: "Meditated", icon: .yesNo)
                ChoiceCard(value: "count", layout: .tile, title: "A count", description: "Glasses", icon: .count)
                ChoiceCard(value: "notes", layout: .tile, title: "Notes", description: "A garden log", icon: .notes)
            }
        }
        .padding()
    }
    .background(Palette.page)
}
