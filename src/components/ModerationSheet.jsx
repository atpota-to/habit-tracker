import { Flag, Ban, UserCheck } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Row, { Group } from './grain/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, blockUser, unblockUser } from '../state/trackerStore.js'
import { openReport, closeSheet } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'

const SUBJECT_LABEL = { account: 'account', tracker: 'tracker', entry: 'activity', challenge: 'challenge' }

// The moderation actions for a target: file a private report, and (for someone
// else's account) block or unblock them. A flat, bordered run of full-width
// rows — the row IS the action; there is no menu chrome around it.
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
    <Sheet open={open} onClose={onClose} title={`Moderate ${thing}`}>
      <Group>
        <Row onPress={report}>
          <span className="g-row-icon">
            <Flag size={16} />
          </span>
          <span className="g-k g-k--stack g-grow">
            <b>Report {thing}</b>
            <span className="g-sub">Sends a private note to the moderators.</span>
          </span>
        </Row>

        {canBlock && (
          <Row onPress={toggleBlock}>
            <span className="g-row-icon">{blocked ? <UserCheck size={16} /> : <Ban size={16} />}</span>
            <span className="g-k g-k--stack g-grow">
              <b>{blocked ? `Unblock ${handleAt}` : `Block ${handleAt}`}</b>
              <span className="g-sub">
                {blocked ? 'They can appear on your surfaces again.' : 'Hide each other’s activity on this app.'}
              </span>
            </span>
            {/* No value chip: the row already reads "Block @alex" — a red "Block"
                against it said the same word twice and looked like a second,
                separately tappable control inside a row that IS the control. */}
          </Row>
        )}
      </Group>

      <p className="g-lede g-mt-4">
        Blocking works on this app’s surfaces. Everything either of you logs stays a public record on the network.
      </p>
    </Sheet>
  )
}
