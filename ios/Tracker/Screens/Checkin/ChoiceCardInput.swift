// A card of words to pick from: one tap logs it (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `CardInput.jsx`).

import SwiftUI
import TrackerKit

struct ChoiceCardInput: View {
    let ask: CheckinCardAsk
    /// The narrowest a pick is, growing with its words.
    @ScaledMetric(relativeTo: .callout) private var narrowest: CGFloat = 120

    var body: some View {
        let chosen = ask.face.answered.last?.entry.choice ?? ""
        BoardLayout(columns: .fitting(narrowest, least: 1), gap: 10) {
            ForEach(CheckinFlow.vocabulary(ask.tracker), id: \.self) { word in
                Pick(word, onCard: true, selected: chosen.isEmpty ? nil : word == chosen, fillsCell: true) { ask.answer(.choice(word)) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: ask.face.question))
    }
}
