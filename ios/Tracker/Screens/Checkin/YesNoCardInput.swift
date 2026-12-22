// A yes or no's card. No is an answer too, a recorded 0 (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `CardInput.jsx`; D-21).

import SwiftUI
import TrackerKit

struct YesNoCardInput: View {
    let ask: CheckinCardAsk

    var body: some View {
        YesNoInput(
            value: ask.logged.map { $0 > 0 ? .yes : .no }, label: ask.face.question, onYes: { ask.answer(.number(1)) },
            onNo: { ask.answer(.number(0)) })
    }
}
