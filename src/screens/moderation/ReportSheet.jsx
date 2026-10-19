// The report sheet (plan P6.12; data-map §3.10, §6.15): THE one place a
// report is written, for a person, a tracker, a check-in, a reply (or a note
// on a challenge) or a challenge. Opened anywhere with
// app/overlays.js#openReport(target) and drawn by app/OverlayHost.jsx; the
// target's shape and the words are utils/moderation.js's. Not drawn in an
// artboard: built from ResponsiveSheet (a sheet on a phone, a dialog from
// 1000px), ChoiceGroup and ChoiceCard, TextArea and PrivacyNote.
//
//   - The title names what is reported ("Report @mira.bsky.social", "Report
//     “Morning run”", "Report this check-in", "Report this reply"), the line
//     under it which one ("Run 8.4 km · Mira Okafor").
//   - A reason (REPORT_REASONS, one ChoiceCard each), then an optional note
//     (up to 1000 characters). Send without a reason says so beside the
//     reasons and moves focus to them.
//   - Send is busy while it goes; a failure says why in ink with the alert
//     icon and leaves everything chosen in place to try again.
//   - Sent: the sheet says so and offers to block whoever it was too (with
//     Undo), unless they are blocked already; Done closes it.
//   - Offline: everything can be chosen; Send says it needs a connection.
//   - Not set up (no backend here, or one with nowhere to keep reports):
//     the sheet says so instead of offering a form it can't send, and still
//     offers Block.
//   - The one privacy sentence: reports go to the app's moderators, never to
//     a public record, and nobody is told who reported them.
//
// A target the viewer may not report (their own, or one without a record)
// closes at once, so the overlay never holds the others back.
import { useEffect, useId, useRef, useState } from 'react'
import { AlertIcon, Button, ChoiceCard, ChoiceGroup, Icons, PrivacyNote, ResponsiveSheet, TextArea } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useSync } from '../../state/syncStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { REPORT_DETAILS_MAX, REPORT_REASONS, reportingEnabled, submitReport } from '../../services/reportService.js'
import { FAILURE_WORDS, canReportTarget, reportDetail, reportFailure, reportSubject, reportTitle, whoWords } from '../../utils/moderation.js'
import { BLOCK_WORDS, blockWithUndo } from './block.js'
import s from './ReportSheet.module.css'

const PRIVATE = 'Reports go to the app’s moderators, not to a public record. Nobody is told who reported them.'

export default function ReportSheet({ open, target, onClose }) {
  const { session } = useAuth()
  const ok = canReportTarget(target, session?.did || null)
  // Nothing this viewer may report: close at once.
  useEffect(() => {
    if (!ok) onClose()
  }, [ok, onClose])
  if (!ok) return null
  return <ReportForm open={open} target={target} onClose={onClose} />
}

function ReportForm({ open, target, onClose }) {
  const { oauthClient } = useAuth()
  const { online } = useSync()
  const { blocks } = useTrackers()
  const offline = online === false
  const [reason, setReason] = useState('')
  const [details, setDetails] = useState('')
  const [busy, setBusy] = useState(false)
  const [sent, setSent] = useState(false)
  const [failure, setFailure] = useState(null) // reportFailure(): what the last send ran into
  const [askReason, setAskReason] = useState(false)
  const reasonsRef = useRef(null)
  const doneRef = useRef(null)
  const closeRef = useRef(null)
  const sentId = useId()
  const errorId = useId()

  const unavailable = !reportingEnabled || failure === 'unavailable'
  const blocked = (blocks || []).some((b) => b.value?.subject === target.did)
  const person = { did: target.did, handle: target.handle, name: target.name }
  const who = whoWords(person)

  // Sent: the form goes, so focus moves to Done (which reads the thanks).
  useEffect(() => {
    if (sent) doneRef.current?.focus()
  }, [sent])
  // A send that finds nowhere to keep reports swaps the form for that news,
  // taking Send with it: focus moves to Close.
  useEffect(() => {
    if (failure === 'unavailable') closeRef.current?.focus()
  }, [failure])

  const choose = (v) => {
    setReason(v)
    setAskReason(false)
  }

  const send = async () => {
    if (busy || offline || unavailable) return
    if (!reason) {
      setAskReason(true)
      reasonsRef.current?.querySelector('input[type="radio"]')?.focus()
      return
    }
    setBusy(true)
    setFailure(null)
    try {
      await submitReport(oauthClient, reportSubject(target), reason, details.trim())
      setSent(true)
    } catch (err) {
      setFailure(reportFailure(err, { online: typeof navigator === 'undefined' ? true : navigator.onLine }))
    } finally {
      setBusy(false)
    }
  }

  const block = () => {
    onClose()
    blockWithUndo(person)
  }
  // Block sits in the body, never the foot: the foot's one primary is Send or Done.
  const blockOffer = !blocked && (
    <div className={s.block}>
      <div>
        <Button variant="secondary" size="sm" onClick={block}>
          {`Block ${who}`}
        </Button>
      </div>
      <p className={s.note}>{BLOCK_WORDS}</p>
    </div>
  )

  if (sent) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title="Report sent"
        footer={
          <Button ref={doneRef} full onClick={onClose} aria-describedby={sentId}>
            Done
          </Button>
        }
      >
        <div className={s.body}>
          <p id={sentId} role="status" className={s.lede}>
            Thank you. The app’s moderators will look at it, and nobody is told it was you.
          </p>
          {blockOffer}
        </div>
      </ResponsiveSheet>
    )
  }

  if (unavailable) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={reportTitle(target)}
        description={reportDetail(target) || undefined}
        footer={
          <Button ref={closeRef} full variant="secondary" onClick={onClose}>
            Close
          </Button>
        }
      >
        <div className={s.body}>
          <p className={s.state} role="status">
            <AlertIcon />
            <span>{FAILURE_WORDS.unavailable}</span>
          </p>
          {blockOffer}
        </div>
      </ResponsiveSheet>
    )
  }

  // Offline right now outranks what the last send ran into.
  const problem = offline ? 'offline' : failure
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={reportTitle(target)}
      description={reportDetail(target) || undefined}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button
            full
            busy={busy}
            busyLabel="Sending the report"
            aria-disabled={offline || undefined}
            aria-describedby={problem ? errorId : undefined}
            onClick={send}
          >
            Send report
          </Button>
        </>
      }
    >
      <div className={s.body}>
        <div ref={reasonsRef} className={s.reasons}>
          <ChoiceGroup legend="What’s wrong?" value={reason} onChange={choose}>
            {REPORT_REASONS.map((r) => (
              <ChoiceCard key={r.value} value={r.value} title={r.label} description={r.help} />
            ))}
          </ChoiceGroup>
          {askReason && (
            <p className={s.error} role="alert">
              <AlertIcon />
              <span>Choose what’s wrong first.</span>
            </p>
          )}
        </div>
        <TextArea
          label="Anything else"
          note="optional"
          rows={3}
          maxLength={REPORT_DETAILS_MAX}
          value={details}
          onChange={(e) => setDetails(e.target.value)}
        />
        {problem && (
          // Offline is a state (polite); a send that failed is news (an alert).
          <p id={errorId} className={s.error} role={problem === 'offline' ? 'status' : 'alert'}>
            {problem === 'offline' ? <Icons.offline size={16} /> : <AlertIcon />}
            <span>{FAILURE_WORDS[problem] || FAILURE_WORDS.error}</span>
          </p>
        )}
        <PrivacyNote kind="off-profile">{PRIVATE}</PrivacyNote>
      </div>
    </ResponsiveSheet>
  )
}
