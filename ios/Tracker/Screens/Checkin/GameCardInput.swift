// A game's card. Its scores are kept on its page, and a match logged there
// answers it (docs/ios/port/11-screens-home-checkin.md §4.5; `CardInput.jsx`;
// D-19).

import SwiftUI
import TrackerKit

struct GameCardInput: View {
    let ask: CheckinCardAsk

    var body: some View {
        CheckinLineInput(
            card: ask.flow.gameCard(ask.tracker, date: ask.date, today: ask.today, reviewing: ask.reviewing), ask: ask)
    }
}
