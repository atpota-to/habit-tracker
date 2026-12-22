// Last night's leftovers, on Home until noon (docs/ios/port/
// 11-screens-home-checkin.md §3.4; D1b): answered now they are dated last
// night, let go they stop asking on this device.

import SwiftUI
import TrackerKit

struct CatchUpCard: View {
    let card: CatchUpCardModel
    @Binding var focus: HomeFocusTurn
    let onLetGo: () -> Void
    @Environment(AppRouter.self) private var router
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        CheckinCatchUp(
            color: card.color, title: card.title, text: card.text,
            answer: .perform { router.openCheckin(card.checkinId, start: card.rkey.map { CheckinStart(rkey: $0) }) },
            onLetGo: onLetGo, answerFocus: $isFocused
        )
        // Its Undo puts it back, and focus with it.
        .onAppear(perform: takeFocus)
        .onChange(of: focus.count, takeFocus)
    }

    private func takeFocus() {
        if focus.settle(on: .answer(card.key)) { isFocused = true }
    }
}
