// `-deleting <state>` (TrackerKit's `PreviewDeletion`): presses Go on deleting
// as the question comes up, so a state of a deletion can be looked at without
// a press; the host and the backend then bring it there.

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewDeletionRun {
    static func go(to state: DeletionSample, in container: AppContainer) async {
        let deletion = container.deletion
        for await isAsked in Observations({ container.router.phase == .deleting && deletion.did != nil && deletion.stage == .question }) where isAsked {
            deletion.press(.goOn)
            break
        }
        guard state == .left else { return }
        for await canLeave in Observations({ deletion.buttons.contains(.leaveRest) }) where canLeave {
            deletion.press(.leaveRest)
            break
        }
    }
}
#endif
