// What the board and a piece of feedback both draw and do (D-60): the vote
// button, the sheet that asks the account's server for permission, and the
// gate every write goes through.
import { useCallback, useState } from 'react'
import { AlertIcon, Button, Icons, ResponsiveSheet } from '../../ui'
import { useFeedbackAccess } from '../../hooks/useFeedback.js'
import { pushToast } from '../../state/toastStore.js'
import { toggleVote } from '../../state/feedbackStore.js'
import { FEEDBACK_COPY, voteLabel, voteWords, writeWords } from '../../utils/feedback.js'
import { formatNum } from '../../utils/format.js'
import s from './Feedback.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

/**
 * The vote: an arrow and the count, pressed once you have voted. `wide` puts
 * the count in words beside the arrow (a piece of feedback's own page).
 */
export function VoteButton({ item, onVote, wide = false }) {
  return (
    <button type="button" className={cx(s.vote, wide && s.voteWide)} aria-pressed={item.voted === true} aria-label={voteLabel(item)} onClick={onVote}>
      <span className={s.voteArrow} aria-hidden="true">
        <Icons.chevronDown size={18} />
      </span>
      <span aria-hidden="true">{wide ? voteWords(item.votes) : formatNum(item.votes)}</span>
    </button>
  )
}

/**
 * Feedback is written to your account, and sign-in doesn't ask for that
 * (backend/lib/scopes.js): the first write that needs it opens this, which
 * says why and starts the trip to the account's server.
 */
export function AllowSheet({ open, onClose, access }) {
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={FEEDBACK_COPY.allow.title}
      description={FEEDBACK_COPY.allow.line}
      footer={
        <Button full busy={access.asking} busyLabel="Leaving for your account’s server" onClick={() => access.ask()}>
          {FEEDBACK_COPY.allow.action}
        </Button>
      }
    >
      {access.error ? (
        <p className={s.sheetAlert} role="alert">
          <AlertIcon />
          <span>{access.error}</span>
        </p>
      ) : null}
    </ResponsiveSheet>
  )
}

/**
 * The gate a write goes through: `guard(write)` runs it when this sign-in
 * may write feedback, and opens the Allow sheet when it is known not to, or
 * when the host refused the write for that reason. `write` resolves the
 * store's `{ ok, error }`. Render `sheet` once on the screen.
 *
 * `role`: what you are to the board ('owner', 'moderator' or null), so one
 * trip asks for everything that role writes. `returnPath`: where the trip
 * comes back to.
 */
export function useAllowGate(role, returnPath) {
  const access = useFeedbackAccess(role, { returnPath })
  const [open, setOpen] = useState(false)
  const known = access.allowed
  const guard = useCallback(
    async (write) => {
      if (known === false) {
        setOpen(true)
        return { ok: false, asked: true }
      }
      const res = await write()
      if (res && !res.ok && res.error?.code === 'SCOPE_MISSING' && !res.error.base) {
        setOpen(true)
        return { ...res, asked: true }
      }
      return res
    },
    [known],
  )
  const sheet = <AllowSheet open={open} onClose={() => setOpen(false)} access={access} />
  return { guard, sheet, access }
}

/** Say a write that failed, unless the Allow sheet is already saying why. */
export function sayFailure(res, fallback) {
  if (!res || res.ok || res.asked) return
  pushToast(writeWords(res.error, fallback), 'error')
}

/** A press on a vote button: through the gate, and said when it fails. */
export function useVote(guard) {
  return useCallback(
    async (item) => {
      const res = await guard(() => toggleVote(item.uri))
      sayFailure(res, 'Your vote didn’t save. Try again.')
    },
    [guard],
  )
}
