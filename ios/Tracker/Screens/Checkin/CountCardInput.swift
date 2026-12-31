// A counter's card: the day's count, up and down, then Log (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `CardInput.jsx#CountCard`).

import SwiftUI
import TrackerKit

struct CountCardInput: View {
    let ask: CheckinCardAsk
    @State private var count: Double

    init(ask: CheckinCardAsk) {
        self.ask = ask
        _count = State(initialValue: CheckinFlow.countStart(ask.tracker, ask.entries, date: ask.date))
    }

    var body: some View {
        let t = ask.tracker, unit = CheckinFlow.unitOf(t)
        CountInput(
            value: $count, step: CheckinFlow.countStep(t), unit: unit.isEmpty ? nil : unit, target: ask.flow.countTarget(t),
            label: CheckinFlow.countLabel(t), picks: ask.flow.countPicks(t).map(\.option)
        ) { ask.answer(.number($0)) }
    }
}
