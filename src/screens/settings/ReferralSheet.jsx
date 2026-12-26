// An invite you haven't answered (a ?ref= link; trackerStore.pendingReferrer),
// asked the same way wherever it is asked (plan P6.15; data-map §2.18,
// §6.12, §6.13). One hook (hooks/useReferralInvite: the inviter's name, the
// yes, no and follow logic, the answer kept for the session) and one set of
// pieces:
//
//   <ReferralPrompt referrer={…} describedBy={noteId} />
//       first run's card (onboarding/ProfileStep): the question, the
//       inviter's handle, "Also follow them", Yes, they did · No thanks, and
//       once answered only the answer, said where the question was. The
//       step's own privacy sentence names the public record (describedBy
//       points Yes at it), so the card carries none of its own.
//   <ReferralSheet open onClose referrer />
//       the Settings row "You were invited · Mira Okafor": the same question
//       as a sheet (a dialog on desktop), the inviter's handle right under
//       it (as a person's name and handle are drawn everywhere), then what a
//       yes does and the one honest line, Yes in the foot. An answer closes
//       it with a toast; onClose(true) says the row that opened it has gone.
//       A yes that couldn't be saved is no answer: the sheet stays open and
//       says why, and the row stays.
//
// Yes writes the referral record (acceptReferral, once; it names who invited
// you, so it is public like a follow), plus a follow when the box is ticked;
// both ride the offline-first outbox, so a yes offline is kept and sent
// later. No thanks writes nothing and forgets the code.
import { useEffect, useId, useState } from 'react'
import { Button, Card, Checkbox, PrivacyNote, ResponsiveSheet } from '../../ui'
import { useReferralInvite } from '../../hooks/useReferralInvite.js'
import { pushToast } from '../../state/toastStore.js'
import { INVITE_PUBLIC, inviteQuestion } from '../../utils/referrals.js'
import s from './ReferralSheet.module.css'

const CREDIT = 'Say yes and they get the credit for bringing you here.'

function FollowBox({ inv }) {
  if (!inv.canFollow) return null
  return <Checkbox label="Also follow them" checked={inv.follow} onChange={(e) => inv.setFollow(e.target.checked)} disabled={inv.busy} />
}

/** First run's card: the question, then only the answer. */
export function ReferralPrompt({ referrer, describedBy, headingLevel = 2, className }) {
  const inv = useReferralInvite(referrer)
  const titleId = useId()
  const H = `h${Math.min(6, Math.max(1, headingLevel))}`
  if (!inv.did) return null
  return (
    <Card className={[s.prompt, className].filter(Boolean).join(' ')} aria-labelledby={titleId} as="section">
      <div className={s.body}>
        <div className={s.head}>
          <H id={titleId} className={s.title}>
            {inviteQuestion(inv.name)}
          </H>
          {inv.handle && <p className={s.handle}>{inv.handle}</p>}
        </div>
        {inv.answer == null && (
          <>
            <p className={s.text}>{CREDIT}</p>
            <FollowBox inv={inv} />
            <div className={s.actions}>
              <Button variant="secondary" size="sm" busy={inv.busy} busyLabel="Saving" onClick={inv.yes} aria-describedby={describedBy}>
                Yes, they did
              </Button>
              <Button variant="text" size="sm" onClick={inv.no} disabled={inv.busy}>
                No thanks
              </Button>
            </div>
          </>
        )}
        {/* Mounted from the start, so the answer (or why a yes couldn't be
            saved, the question still there) is read out when it lands. */}
        <p className={inv.words || inv.error ? s.text : 'sr'} role="status">
          {inv.words || inv.error}
        </p>
      </div>
    </Card>
  )
}

/**
 * @param {{ open: boolean, onClose: (answered?: boolean) => void, referrer: { did: string, ref?: string } | null }} props
 */
export default function ReferralSheet({ open, onClose, referrer }) {
  // Answering clears the store's pending invite at once; the sheet keeps the
  // one it opened with until it has closed.
  const [held, setHeld] = useState(null)
  useEffect(() => {
    if (open && referrer?.did) setHeld(referrer)
  }, [open, referrer])
  const inv = useReferralInvite(held || referrer)
  const noteId = useId()

  // An answer closes the sheet and says what happened in a toast; a yes
  // that couldn't be saved keeps it open, the reason in the sheet.
  const answered = (r) => {
    if (!r || r.error) return
    pushToast(r.words, 'info', 4000)
    onClose(true)
  }
  const yes = async () => answered(await inv.yes())
  const no = () => answered(inv.no())

  return (
    <ResponsiveSheet
      open={open}
      onClose={() => !inv.busy && onClose()}
      title={inviteQuestion(inv.name)}
      // The handle sits under the name in the title, as it does everywhere.
      description={inv.handle || CREDIT}
      footer={
        <>
          <Button variant="secondary" data-final="" onClick={no} disabled={inv.busy}>
            No thanks
          </Button>
          <Button full data-final="" onClick={yes} busy={inv.busy} busyLabel="Saving" aria-describedby={noteId}>
            Yes, they did
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        {inv.handle && <p className={s.text}>{CREDIT}</p>}
        <FollowBox inv={inv} />
        <PrivacyNote kind="public" id={noteId}>
          {INVITE_PUBLIC}
        </PrivacyNote>
        <p className={inv.error ? s.text : 'sr'} role="status">
          {inv.error}
        </p>
      </div>
    </ResponsiveSheet>
  )
}
