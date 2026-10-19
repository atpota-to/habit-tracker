// An invite you haven't answered (a ?ref= link opened after first run;
// trackerStore.pendingReferrer). First run asks in its profile step; this is
// the same question for anyone already set up, from the "You were invited"
// row: Yes, they did (writes the referral record, plus a follow when asked)
// or No thanks (writes nothing and forgets the code).
import { useEffect, useState } from 'react'
import { Button, Checkbox, ResponsiveSheet } from '../../ui'
import { acceptReferral, declineReferral, followUser } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import s from './Settings.module.css'

/**
 * @param {{ open: boolean, onClose: (answered?: boolean) => void, referrer: { did: string } | null, who: string }} props
 *   who: the inviter as the row names them ("Mira Okafor", "@mira.bsky.social").
 *   onClose(true) after an answer: the row that opened the sheet is gone.
 */
export default function ReferralSheet({ open, onClose, referrer, who }) {
  const [follow, setFollow] = useState(false)
  const [busy, setBusy] = useState(false)
  // Answering clears the store's pending invite at once; the sheet keeps the
  // one it opened with until it has closed.
  const [held, setHeld] = useState(null)
  useEffect(() => {
    if (open && referrer?.did) setHeld({ did: referrer.did, who })
  }, [open, referrer?.did, who])
  useEffect(() => {
    if (open) setFollow(false)
  }, [open])
  const did = held?.did || referrer?.did || null
  const name = held?.who || who || 'Someone'

  const yes = async () => {
    if (!did) return onClose(true)
    setBusy(true)
    try {
      const res = await acceptReferral()
      if (follow) await followUser(did)
      pushToast(res?.ok === false ? 'That invite was already answered.' : `Thanks. ${name} gets the credit.`)
      onClose(true)
    } catch {
      pushToast('Couldn’t save that. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }
  const no = () => {
    declineReferral()
    pushToast('No problem. Nothing was saved.')
    onClose(true)
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={() => !busy && onClose()}
      title={`${name} invited you`}
      description="Say yes and they get the credit for bringing you here. A yes is a public record, like a follow."
      footer={
        <>
          <Button variant="secondary" onClick={no} disabled={busy}>
            No thanks
          </Button>
          <Button full onClick={yes} busy={busy} busyLabel="Saving">
            Yes, they did
          </Button>
        </>
      }
    >
      <div className={s.sheetExtra}>
        <Checkbox label="Also follow them" checked={follow} onChange={(e) => setFollow(e.target.checked)} />
      </div>
    </ResponsiveSheet>
  )
}
