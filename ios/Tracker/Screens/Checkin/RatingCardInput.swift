// A rating's card: one tap logs it and moves on (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `CardInput.jsx`).

import SwiftUI
import TrackerKit

struct RatingCardInput: View {
    let ask: CheckinCardAsk

    var body: some View {
        RatingInput(
            options: CheckinFlow.ratingOptions(ask.tracker), value: ask.logged.map { Int(jsRound($0)) }, label: ask.face.question
        ) { ask.answer(.number(Double($0))) }
    }
}
