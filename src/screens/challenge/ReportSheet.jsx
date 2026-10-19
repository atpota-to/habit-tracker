// Report a challenge (data-map §6.11, §3.10), from the challenge's More menu.
// The report flow profiles use (screens/profile/Moderation.jsx), with a
// challenge as its subject: `{ type: 'challenge', uri, did, collection }`.
//
// - Private: it goes to the app's backend (services/reportService), never to
//   a public record, and the challenge's maker isn't told. It needs a
//   connection and says so offline; without a backend the menu leaves it out
//   (`canReportChallenge`).
// - A reason first; anything else is optional.
import { useEffect, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, PrivacyNote, ResponsiveSheet, TextArea } from '../../ui'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { REPORT_DETAILS_MAX, REPORT_REASONS, reportingEnabled, submitReport } from '../../services/reportService.js'
import { useAuth } from '../../hooks/useAuth.js'
import { splitAtUri } from '../../utils/permalinks.js'
import s from './Challenge.module.css'

export const canReportChallenge = reportingEnabled

/** Who made it: the repo of either uri form (a space-form uri names its author). */
const challengeOwner = (uri) => splitAtUri(uri)?.did || null

export default function ReportSheet({ open, onClose, challenge }) {
  const { oauthClient } = useAuth()
  const { online } = useSync()
  const [reason, setReason] = useState('')
  const [details, setDetails] = useState('')
  const [busy, setBusy] = useState(false)
  const offline = online === false
  const name = challenge?.value?.name

  useEffect(() => {
    if (!open) return
    setReason('')
    setDetails('')
    setBusy(false)
  }, [open])

  const send = async () => {
    if (busy || offline) return
    if (!reason) {
      pushToast('Choose a reason first', 'info', 3000)
      return
    }
    setBusy(true)
    try {
      await submitReport(
        oauthClient,
        { type: 'challenge', uri: challenge.uri, did: challengeOwner(challenge.uri), collection: TRACKER_COLLECTIONS.challenge },
        reason,
        details.trim(),
      )
      onClose?.()
      pushToast('Report sent. Thank you.', 'success', 3500)
    } catch {
      pushToast('Couldn’t send the report. Try again.', 'error', 4000)
    } finally {
      setBusy(false)
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={name ? `Report “${name}”` : 'Report this challenge'}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full busy={busy} busyLabel="Sending" disabled={offline} onClick={send}>
            Send report
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup legend="What’s wrong?" value={reason} onChange={setReason}>
          {REPORT_REASONS.map((r) => (
            <ChoiceCard key={r.value} value={r.value} title={r.label} description={r.help} />
          ))}
        </ChoiceGroup>
        <TextArea label="Anything else" note="Optional" rows={3} maxLength={REPORT_DETAILS_MAX} value={details} onChange={(e) => setDetails(e.target.value)} />
        <PrivacyNote kind="off-profile">
          {offline
            ? 'Reporting needs a connection. Try again when you’re back online.'
            : 'Reports go to the app’s moderators, not to a public record. Whoever made it isn’t told who reported it.'}
        </PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}
