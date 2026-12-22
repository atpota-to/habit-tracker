// A form's card: the same again as last time, or its rows to fill in (docs/
// ios/port/11-screens-home-checkin.md §4.5; `CardInput.jsx#WorkoutCard`; D2c).

import SwiftUI
import TrackerKit

struct WorkoutCardInput: View {
    let ask: CheckinCardAsk
    @State private var isEditing: Bool
    @AccessibilityFocusState private var isAtChange: Bool

    init(ask: CheckinCardAsk) {
        self.ask = ask
        _isEditing = State(initialValue: Self.repeats(ask) == nil)
    }

    /// The session the card reads back; nil with none, where the form is all
    /// there is.
    private static func repeats(_ ask: CheckinCardAsk) -> RepeatCard? {
        ask.flow.repeatCard(
            ask.tracker, entries: ask.entries, answered: ask.face.answered, date: ask.date, today: ask.today, reviewing: ask.reviewing)
    }

    var body: some View {
        let card = Self.repeats(ask)
        if let card, !isEditing {
            RepeatForm(
                title: card.title, rows: card.rows.map { .init(name: $0.name, detail: $0.detail) }, repeatLabel: card.primary,
                onRepeat: { if card.keeps { ask.keep() } else { ask.answer(card.answer) } }, editLabel: card.change,
                onEdit: { isEditing = true }, editFocus: $isAtChange)
        } else {
            WorkoutFormView(ask: ask, seeds: card?.entries ?? [], cancel: card.map { _ in { close() } })
        }
    }

    private func close() {
        isEditing = false
        Task { isAtChange = true }
    }
}
