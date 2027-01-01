// A moderator's confirm (docs/ios/port/28-moderation.md §6;
// `src/screens/moderation/ModerateSheet.jsx`; web D-64): asked before an
// account is kept off feeds or no longer shown, the two that reach more than
// one record. It says what the action does, what it leaves, and that the
// person isn't told. A failure keeps the sheet: its toast says why.

import SwiftUI
import TrackerKit

struct ModerateSheet: View {
    let target: ReportTarget
    let choice: ModeratorChoice
    let close: () -> Void
    @AsModerator private var staff

    var body: some View {
        if let staff, let action = choice.action {
            let words = Moderator.confirmWords(action, target)
            ConfirmSheet(
                title: words.title, message: words.description,
                keep: ConfirmAnswer("Cancel") { close() },
                confirm: ConfirmAnswer(words.confirm) {
                    if await staff.actions.run(choice, on: target) { close() }
                }, busyLabel: "Working")
        } else {
            // Nothing this viewer may do: closed at once, so it never holds
            // the next sheet back.
            Color.clear.onAppear(perform: close)
        }
    }
}
