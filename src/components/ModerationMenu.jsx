import Btn from './mt/Btn.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { openModeration, openReport } from '../state/uiStore.js'

// The moderation words on someone else's profile, activity thread, tracker
// line or league — "Report · Block" (Profile.dc.html).
//
// MULTITRACK kills the "⋯" menu: an icon may only appear where a word cannot
// (§J), and both of these are words. Report goes straight to the reason
// picker; Block opens the moderation sheet, which owns the block/unblock
// toggle and states what blocking does and does not do.
//
// Renders nothing for your own content/account.
// `target`: { type:'account'|'tracker'|'entry'|'challenge', did, uri?, collection?, handle?, label? }.
export default function ModerationMenu({ target, className = '', label = 'More options' }) {
  const { session } = useAuth()
  if (!target?.did || target.did === session?.did) return null

  const act = (fn) => (e) => {
    e.stopPropagation()
    fn(target)
  }

  const who = target.handle ? `@${target.handle}` : 'this account'

  return (
    <span className={`mt-flex mt-gap-2 mt-nowrap${className ? ` ${className}` : ''}`} role="group" aria-label={label}>
      <Btn variant="text" onClick={act(openReport)} ariaLabel={`Report ${target.label || who}`}>
        Report
      </Btn>
      <span className="mt-dim" aria-hidden="true">
        ·
      </span>
      <Btn variant="text" onClick={act(openModeration)} ariaLabel={`Block ${who}`}>
        Block
      </Btn>
    </span>
  )
}
