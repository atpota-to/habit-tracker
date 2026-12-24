// A challenge's sheets from the launch arguments, for pictures (docs/ios/port/
// 13-screens-social-you.md §7.9 to §7.12): the page `-route` names opens the
// one asked for as soon as your place in it is known.
//
//     -route "challenge:Autumn kilometres" -challenge-sheet edit
//
// join, invite, edit, leave or delete.

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewChallenge {
    static func open(_ model: ChallengePageModel, _ facts: ChallengePage.Facts, now: Date) {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-challenge-sheet"), arguments.indices.contains(at + 1) else { return }
        switch arguments[at + 1] {
        case "join": model.openJoin()
        case "invite": model.openInvite()
        case "edit": model.openEdit(facts, now: now)
        case "leave": model.openLeave()
        case "delete": model.openDelete()
        default: break
        }
    }
}
#endif
