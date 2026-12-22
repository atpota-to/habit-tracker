// What stands beside the iPad's card: this tracker's week and its last note
// (docs/ios/port/11-screens-home-checkin.md §4.6; `Checkin.jsx#Context`; DD2).
// A phone's rating card has the week on itself.

import SwiftUI
import TrackerKit

struct CheckinContextColumn: View {
    let ask: CheckinCardAsk

    var body: some View {
        let kind = ask.face.kind, tracker = ask.tracker, flow = ask.flow
        let panels = flow.contextPanels(tracker, kind: kind, entries: ask.entries, date: ask.date, today: ask.today)
        // Its place is kept with nothing to say, so the card stays centred.
        VStack(spacing: Space.s4) {
            ForEach(panels) { panel in
                switch panel.kind {
                case .words: CheckinPanel(title: panel.title, text: panel.text, note: panel.note)
                case .line:
                    CheckinPanel(title: panel.title, text: panel.text, note: panel.note) { RatingWeekChart(ask: ask, tone: .dark) }
                case .bars(let week):
                    CheckinPanel(title: panel.title, text: panel.text, note: panel.note) {
                        MiniBars(
                            values: week.values, labels: week.labels, longLabels: week.longLabels, todayIndex: week.todayIndex,
                            pending: week.todayEmpty ? .half : .none, tone: .dark
                        ) { flow.weekFigure(tracker, kind: kind, $0) }
                    }
                }
            }
        }
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: A11yText.aboutLabel(ask.face.name)))
        .accessibilityHidden(panels.isEmpty)
    }
}

/// A rating's days so far this week, joined.
struct RatingWeekChart: View {
    let ask: CheckinCardAsk
    let tone: MiniLine.Tone

    var body: some View {
        let flow = ask.flow, tracker = ask.tracker
        let week = flow.weekSeries(tracker, ask.entries, date: ask.date, today: ask.today)
        if case .line(_, let low, let high) = flow.ratingLine(tracker, week) {
            MiniLine(
                values: week.values, labels: week.labels, longLabels: week.longLabels, todayIndex: week.todayIndex, min: low, max: high,
                pending: week.todayEmpty, tone: tone
            ) { flow.weekFigure(tracker, kind: .rating, $0) }
        }
    }
}
