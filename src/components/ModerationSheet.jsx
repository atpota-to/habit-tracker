import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useTrackers, blockUser, unblockUser } from '../state/trackerStore.js'
import { openReport } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'

const SUBJECT_LABEL = {
  account: 'account',
  tracker: 'track',
  entry: 'mark',
  challenge: 'league',
}

// The two moderation actions for a target: a private report, and (for someone
// else's account) block or unblock. Two rows — the row IS the action, and
// there is no menu chrome around it.
//
// The page at /moderate (uiStore.openModeration). The target — an account, a
// track, a mark or a league — is not something for an address bar, so it rides
// history.state as the `hint`; opened cold, without one, the page says so and
// offers the way back rather than guessing.
export default function ModerationSheet() {
  const close = useClosePage('/')
  const { state } = useLocation()
  const target = state?.hint?.target || null
  const { session } = useAuth()
  const { blocks } = useTrackers()
  const did = target?.did
  const thing = SUBJECT_LABEL[target?.type] || 'content'
  const handleAt = target?.handle ? `@${target.handle}` : 'this account'
  const blocked = !!did && blocks.some((b) => b.value?.subject === did)
  const canBlock = !!did && did !== session?.did

  const report = () => openReport(target) // the reason picker opens over this page
  const toggleBlock = () => {
    if (blocked) {
      unblockUser(did)
      pushToast(`Unblocked ${handleAt}`, 'success')
    } else {
      blockUser(did)
      pushToast(`Blocked ${handleAt}`, 'success')
    }
    close()
  }

  if (!target) {
    return (
      <PageFrame title="Moderate" onClose={close}>
        <Empty
          title="Nothing to moderate"
          copy="Report or block from a profile, a mark, a track or a league — opening it there brings the thing with it."
          action={<Btn onClick={close}>Back</Btn>}
        />
      </PageFrame>
    )
  }

  return (
    <PageFrame
      title={`Moderate ${thing}`}
      left={
        <button type="button" className="mt-s mt-dim" onClick={close}>
          Cancel
        </button>
      }
      onClose={close}
    >
      <Group>
        <Row
          k="Report"
          v={`Report this ${thing}`}
          t="›"
          onClick={report}
          note="A private note to the moderators. The person you report is never told."
        />
        {canBlock ? (
          <Row
            k={blocked ? 'Unblock' : 'Block'}
            v={blocked ? `Unblock ${handleAt}` : `Block ${handleAt}`}
            t="›"
            onClick={toggleBlock}
            note={
              blocked
                ? 'They can appear on your surfaces again.'
                : 'You each disappear from the other’s feed, profiles and notifications here.'
            }
          />
        ) : null}
      </Group>

      <p className="mt-copy mt-dim mt-mt-3">
        Blocking works on this app’s surfaces. Everything either of you logs stays a public record on the network.
      </p>
    </PageFrame>
  )
}
