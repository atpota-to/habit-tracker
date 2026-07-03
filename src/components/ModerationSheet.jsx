import { Flag, Ban, UserCheck } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, blockUser, unblockUser } from '../state/trackerStore.js'
import { openReport, closeSheet } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'

const SUBJECT_LABEL = { account: 'account', tracker: 'tracker', entry: 'activity', challenge: 'challenge' }

// A small action sheet offering the moderation actions for a target: file a
// private report, and (for someone else's account) block or unblock them.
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
      <div className="stack" style={{ gap: 8 }}>
        <button type="button" className="mod-action" onClick={report}>
          <Flag size={18} />
          <div className="grow">
            <div className="strong">Report {thing}</div>
            <div className="tiny muted">Send a private note to the moderators.</div>
          </div>
        </button>

        {canBlock && (
          <button type="button" className={`mod-action${blocked ? '' : ' danger-text'}`} onClick={toggleBlock}>
            {blocked ? <UserCheck size={18} /> : <Ban size={18} />}
            <div className="grow">
              <div className="strong">{blocked ? `Unblock ${handleAt}` : `Block ${handleAt}`}</div>
              <div className="tiny muted">
                {blocked ? 'They can appear on your surfaces again.' : "Hide each other's activity on this app."}
              </div>
            </div>
          </button>
        )}
      </div>
    </Sheet>
  )
}
