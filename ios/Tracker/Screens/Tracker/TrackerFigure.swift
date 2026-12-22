// The inspector's figure (docs/ios/port/12-screens-trackers.md §7.3, artboard
// DD3; `src/screens/tracker/TrackerBody.jsx#TrackerFigure`): what the page's
// head says, on the panel's own ground. "This week", "14.1 of 20 km", the bar,
// the note.

import SwiftUI
import TrackerKit

struct TrackerFigure: View {
    let hero: HeroModel
    @Environment(\.trackerLabel) private var label

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if !hero.label.isEmpty {
                Text(verbatim: hero.label).type(.secondary, weight: .bold).foregroundStyle(Palette.dim)
            }
            if let value = hero.value {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s2) { figure(value) }
                    VStack(alignment: .leading, spacing: Space.s1) { figure(value) }
                }
            }
            if let progress = hero.progress {
                // The words round it say the same.
                ProgressBar(value: progress.value, max: progress.max, mark: progress.mark)
            }
            if !hero.note.isEmpty {
                Text(verbatim: hero.note).type(.secondary).foregroundStyle(Palette.ink2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.s5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.spoken(hero)))
    }

    @ViewBuilder private func figure(_ value: String) -> some View {
        // The display face at 40 on 44.
        Text(verbatim: value).type(.question).foregroundStyle(Palette.ink)
        if !hero.unit.isEmpty { Text(verbatim: hero.unit).type(.row).foregroundStyle(label.palette.ink) }
    }

    /// "This week, 14.1 of 20 km. 5.9 km to go this week."
    static func spoken(_ hero: HeroModel) -> String {
        let figure = SolidHeroWords.figure(label: hero.label, value: hero.value, unit: hero.unit.isEmpty ? nil : hero.unit, aside: nil)
        return [figure, hero.note].filter { !$0.isEmpty }.joined(separator: ". ")
    }
}
