import Sheet from './mt/Sheet.jsx'
import Row, { Group } from './mt/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, blockUser, unblockUser } from '../state/trackerStore.js'
import { openReport, closeSheet } from '../state/uiStore.js'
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
export default function ModerationSheet({ open, target, onClose }) {
  const { session } = useAuth()
  const { blocks } = useTrackers()
  const did = target?.did
  const thing = SUBJECT_LABEL[target?.type] || 'content'
  const handleAt = target?.handle ? `@${target.handle}` : 'this account'
  const blocked = !!did && blocks.some((b) => b.value?.subject === did)
  const canBlock = !!did && did !== session?.did

  const report = () => openReport(target) // swaps this sheet for the reason picker
  const toggleBlock = () => {
    if (blocked) {
      unblockUser(did)
      pushToast(`Unblocked ${handleAt}`, 'success')
    } else {
      blockUser(did)
      pushToast(`Blocked ${handleAt}`, 'success')
    }
    closeSheet()
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={`Moderate ${thing}`}
      scrim={false}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Cancel
        </button>
      }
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
    </Sheet>
  )
}
