// What stands in a page's place once a moderator took it down
// (docs/ios/port/28-moderation.md §5; `src/screens/moderation/TakenDown.jsx`;
// web D-61): that it isn't available and why, in one line, the same for
// everyone but its owner, who is shown their own things as ever and isn't
// told. A moderator gets the button that undoes it, and a page may put a
// button of its own beside it (`extra`: a challenge someone joined has
// "Remove it from your list").

import SwiftUI
import TrackerKit

struct TakenDownView<Extra: View>: View {
    /// "profile", "tracker", "check-in", "challenge".
    let noun: String
    /// What the page is of.
    let target: ReportTarget
    /// The account is no longer shown, rather than this one record hidden.
    let stopped: Bool
    @ViewBuilder let extra: Extra
    @AsModerator private var staff

    init(noun: String, target: ReportTarget, stopped: Bool, @ViewBuilder extra: () -> Extra) {
        self.noun = noun
        self.target = target
        self.stopped = stopped
        self.extra = extra()
    }

    var body: some View {
        EmptyState(title: TakenDown.title(noun), message: TakenDown.line(stopped: stopped), icon: .eyeOff, live: true) {
            extra
            if let staff, let undo = TakenDown.undo(staff.index, target, stopped: stopped) {
                Button(undo.choice.label) { staff.run(undo.choice, on: undo.target) }.buttonStyle(.concept(.secondary, size: .sm))
            }
        }
    }
}

extension TakenDownView where Extra == EmptyView {
    init(noun: String, target: ReportTarget, stopped: Bool) {
        self.init(noun: noun, target: target, stopped: stopped) { EmptyView() }
    }
}
