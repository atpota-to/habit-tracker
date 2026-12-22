// The answer on a check-in's card, by the tracker's kind (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `src/screens/checkin/CardInput.jsx`). Each
// input keeps what is being typed or chosen, as TrackerKit's own model of that
// card, for as long as its card is up: the screen swaps cards by identity, so
// the next one starts afresh.

import SwiftUI
import TrackerKit

/// The card up and what it answers to.
@MainActor struct CheckinCardAsk {
    let session: CheckinSessionViewModel
    let item: SequenceItem
    let face: CheckinFace
    /// All of the tracker's.
    let entries: [EntryRef]

    init(_ session: CheckinSessionViewModel, _ item: SequenceItem, desktop: Bool) {
        self.session = session
        self.item = item
        face = session.face(item, desktop: desktop)
        entries = session.entries(item)
    }

    var tracker: TrackerRef { item.tracker }
    var flow: CheckinFlow { session.flow }
    var date: String { session.date }
    var today: String { session.engine.today }
    var reviewing: Bool { face.reviewing }

    /// The day's own figure, on a card gone back to.
    var logged: Double? {
        reviewing ? CheckinFlow.realValue(tracker, CheckinFlow.dayEntry(entries, date: date)) : nil
    }

    func answer(_ answer: CheckinFlowEngine.Answer) { session.answer(item, answer) }
    /// Keep it as it is, and go on.
    func keep() { session.send(.next) }
}

struct CheckinCardInput: View {
    let ask: CheckinCardAsk

    var body: some View {
        switch ask.face.kind {
        case .rating: RatingCardInput(ask: ask)
        case .yesno: YesNoCardInput(ask: ask)
        case .count: CountCardInput(ask: ask)
        case .amount: AmountCardInput(ask: ask)
        case .note: NoteCardInput(ask: ask)
        case .choice: ChoiceCardInput(ask: ask)
        case .workout: WorkoutCardInput(ask: ask)
        case .time: TimeCardInput(ask: ask)
        case .project: ProjectCardInput(ask: ask)
        case .game: GameCardInput(ask: ask)
        }
    }
}

extension QuickPick {
    /// As `PickGroup` takes it.
    var option: PickOption<Double> { PickOption(value: value, title: label, sub: sub) }
}
