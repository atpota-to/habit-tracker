// An amount's card: the figure it is likely to be, dragged, nudged or typed,
// then Log (docs/ios/port/11-screens-home-checkin.md §4.5;
// `CardInput.jsx#AmountCard`). A measured amount works in the reader's unit.

import SwiftUI
import TrackerKit

struct AmountCardInput: View {
    let ask: CheckinCardAsk
    @State private var card: AmountCard
    @Environment(\.trackerLabel) private var label

    init(ask: CheckinCardAsk) {
        self.ask = ask
        _card = State(initialValue: AmountCard(ask.flow, ask.tracker, entries: ask.entries, date: ask.date))
    }

    /// What the card's figures are read from.
    private struct Source: Equatable {
        var tracker: TrackerRef
        var entries: [EntryRef]
        var viewer: UnitsViewer
    }

    var body: some View {
        AmountInput(
            value: $card.value, step: card.step, decimals: card.decimals, range: card.lower ... max(card.lower, card.upper ?? .infinity),
            unit: card.unit.isEmpty ? nil : card.unit, label: card.label, picks: card.picks.map(\.option), hint: ask.face.footHint,
            showsHint: false,
            onLog: { value in
                card.value = value
                if let answer = card.log() { ask.answer(answer) }
            })
        if card.saysZero {
            Text(verbatim: AmountCard.zeroWords).type(.secondary, weight: .bold).foregroundStyle(label.palette.onSolid)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .saysOnAppear(AmountCard.zeroWords)
        }
        Color.clear.frame(height: 0).accessibilityHidden(true)
            .onChange(of: Source(tracker: ask.tracker, entries: ask.entries, viewer: ask.flow.viewer)) {
                card.update(ask.flow, ask.tracker, entries: ask.entries, date: ask.date)
            }
    }
}
