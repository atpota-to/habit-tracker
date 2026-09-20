import Btn from '../mt/Btn.jsx'
import FollowButton from '../FollowButton.jsx'
import ModerationMenu from '../ModerationMenu.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useTrackers, unblockUser } from '../../state/trackerStore.js'
import { openChallengeCreate, openReport } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'

// The foot of somebody else's profile — Profile.dc.html's last band:
// `Follow` (ink) · `Invite to a league` (outline) · `Report` · `Block`, the
// two moderation words pushed to the far right in the quiet voice.
//
// It lives in the FOOT, not under the head: the sheet hands it to
// `Sheet foot` and the page declares it as the dock's action row, so the
// actions sit at the thumb on a phone and in the desk foot on a desktop.
//
// Renders nothing for yourself. While you have the account blocked the one
// action is the way back out of it (`Unblock`), so the follow and the invite
// step aside rather than offering a contradiction.
export default function ProfileActions({ did, handle = '' }) {
  const { session } = useAuth()
  const { blocks } = useTrackers()
  if (!did || did === session?.did) return null

  const blocked = blocks.some((b) => b.value?.subject === did)
  const who = handle ? `@${handle}` : 'this account'
  const target = { type: 'account', did, handle }

  if (blocked) {
    return (
      <>
        <Btn
          variant="line"
          ariaLabel={`Unblock ${who}`}
          onClick={() => {
            unblockUser(did)
            pushToast(`Unblocked ${who}`, 'success')
          }}
        >
          Unblock
        </Btn>
        <span className="mt-you-foot-r">
          <Btn variant="text" ariaLabel={`Report ${who}`} onClick={() => openReport(target)}>
            Report
          </Btn>
        </span>
      </>
    )
  }

  return (
    <>
      <FollowButton did={did} variant="ink" size="m" />
      <Btn variant="line" onClick={() => openChallengeCreate(null, { invite: { did, handle } })}>
        Invite to a league
      </Btn>
      <span className="mt-you-foot-r">
        <ModerationMenu target={target} />
      </span>
    </>
  )
}
