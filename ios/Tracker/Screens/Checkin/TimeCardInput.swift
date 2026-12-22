// A time tracker's card: its clock, or a length typed in minutes (docs/ios/
// port/11-screens-home-checkin.md §4.5; `CardInput.jsx#TimeCard`). TrackerKit's
// `TimeCard` says which it draws.

import SwiftUI
import TrackerKit

struct TimeCardInput: View {
    let ask: CheckinCardAsk
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout
    @State private var card: TimeCard
    @AccessibilityFocusState private var isAtFigure: Bool
    @AccessibilityFocusState private var isAtChange: Bool
    @AccessibilityFocusState private var isAtSwitch: Bool

    init(ask: CheckinCardAsk) {
        self.ask = ask
        _card = State(initialValue: TimeCard(
            ask.flow, ask.tracker, answered: ask.face.answered, date: ask.date, today: ask.today, reviewing: ask.reviewing,
            running: ask.session.running))
    }

    var body: some View {
        ClockReader { clock in
            VStack(spacing: 10) {
                drawn(
                    card.face(
                        ask.flow, ask.tracker, entries: ask.entries, answered: ask.face.answered, date: ask.date, today: ask.today,
                        reviewing: ask.reviewing, running: clock.running, other: other(clock)),
                    seconds: clock.liveSeconds)
            }
        }
        .onChange(of: store.runningTimer) { card.follow(ask.flow, ask.tracker, date: ask.date, running: store.runningTimer) }
    }

    /// A clock that starting this card's would stop: another tracker's, or this
    /// one's from another day.
    private func other(_ clock: ClockReading) -> TimeCard.OtherClock? {
        guard let running = clock.running, !ask.face.clockRunning, let tracker = store.tracker(byUri: running.trackerUri) else { return nil }
        return TimeCard.OtherClock(name: CheckinFlow.nameOf(tracker), seconds: clock.liveSeconds)
    }

    private var categories: [PickOption<String>] {
        CheckinFlow.categories(ask.tracker).map { PickOption(value: $0, title: $0) }
    }

    @ViewBuilder private func drawn(_ face: TimeCard.Face, seconds: Int) -> some View {
        switch face {
        case .running(let line, let category):
            ClockFace(
                running: true, elapsed: seconds, line: line, categories: categories, category: category, timerLabel: ask.face.name,
                onStart: {}, onStop: { ask.answer(.stopClock) })
        case .logged(let rows):
            RepeatForm(
                title: RepeatCard.ownTitle, rows: rows.map { .init(name: $0.name, detail: $0.detail) },
                repeatLabel: RepeatCard.primary(keeps: true), onRepeat: ask.keep, editLabel: RepeatCard.change(keeps: true),
                onEdit: { show(.amount) }, editFocus: $isAtChange)
        case .amount(let logLabel, let back):
            if !categories.isEmpty {
                PickGroup(
                    label: DesignStrings.category, options: categories, selection: card.category, onChange: { card.category = $0 },
                    onCard: true, columns: min(3, categories.count))
            }
            // On iPad the way back and Log share a row, so the card and its
            // foot fit a short window.
            let sharesRow = layout == .desktop
            AmountInput(
                value: $card.minutes, step: TimeCard.minuteStep, range: TimeCard.minuteRange, unit: "minutes",
                label: TimeCard.amountLabel(ask.tracker), picks: TimeCard.minutePicks.map(\.option), logLabel: logLabel,
                showLog: !sharesRow, onLog: { log($0) }, figureFocus: $isAtFigure)
            if sharesRow {
                ButtonRow(spacing: Space.s2) {
                    if let back { wayBack(back) }
                    Button(logLabel) { log(card.minutes) }.buttonStyle(.concept(.onSolid, full: true))
                }
            } else if let back {
                wayBack(back)
            }
        case .clock(let line):
            ClockFace(
                running: false, elapsed: 0, line: line, startLabel: "Start the clock", categories: categories, category: card.category,
                timerLabel: ask.face.name, onCategory: { card.category = $0 },
                onStart: { ask.answer(.startClock(category: card.category)) }, onStop: {})
            Button("Log a time instead") { show(.amount) }
                .buttonStyle(.concept(.onSolidOutline, size: .sm, full: layout == .phone))
                .accessibilityFocused($isAtSwitch)
        }
    }

    private func wayBack(_ mode: TimeCard.Mode) -> some View {
        Button(TimeCard.backLabel(mode)) { show(mode) }.buttonStyle(.concept(.onSolidOutline, size: .sm, full: layout == .phone))
    }

    private func log(_ minutes: Double) {
        card.minutes = minutes
        if let answer = card.answer { ask.answer(answer) }
    }

    /// Draws another of the three, and puts VoiceOver on what it is for.
    private func show(_ mode: TimeCard.Mode) {
        card.show(mode)
        Task {
            switch mode {
            case .amount: isAtFigure = true
            case .logged: isAtChange = true
            case .clock: isAtSwitch = true
            }
        }
    }
}
