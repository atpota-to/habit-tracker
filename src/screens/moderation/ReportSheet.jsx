// The report sheet (plan P6.12; data-map §3.10, §6.15): THE one place a
// report is written, for a person, a tracker, a check-in, a reply (or a note
// on a challenge) or a challenge. Opened anywhere with
// app/overlays.js#openReport(target) and drawn by app/OverlayHost.jsx; the
// target's shape and the words are utils/moderation.js's. Not drawn in an
// artboard: built from ResponsiveSheet (a sheet on a phone, a dialog from
// 1000px), ChoiceGroup and ChoiceCard, TextArea, PrivacyNote and Button.
//
//   - The title names what is reported ("Report Mira Okafor", "Report
//     “Morning run”", "Report this check-in", "Report this reply"), the line
//     under it which one ("Run 8.4 km · Mira Okafor"; an account's handle),
//     and under that the one privacy sentence, a PrivacyNote with the
//     eye-slash (it never reaches a profile or a feed): reports go to the
//     app's moderators, never to a public record, and nobody is told who
//     reported them. It sits in the sheet's head, which never scrolls, so it
//     is always whole, whatever the state adds to the body.
//   - A reason (REPORT_REASONS, one ChoiceCard each, required), then an
//     optional note (up to 1000 characters). Send without a reason says so
//     beside the reasons (the group is marked invalid and described by it)
//     and moves focus to them.
//   - Send is busy while it goes; a failure says why in ink with the alert
//     icon, at the top of the body (scrolled into view), and leaves
//     everything chosen in place to try again. A lapsed sign-in turns Send
//     into Sign in (the foot's one primary, the same button, so focus
//     stays on it), and keeps the reason and the note for this same report
//     until it is back (sessionStorage, utils/moderation.js#reportDraftKey).
//   - Whenever the body holds more than it shows (a short window, a state
//     that adds a line), a fade and a hairline sit at its foot until you
//     scroll to the end, so a field cut off by the foot reads as more below;
//     once it is scrolled, the same at its top, under the head.
//   - Sent: the sheet says so and offers to block whoever it was too (with
//     Undo, and the words that say what a block does), unless they are
//     blocked already; Done closes it.
//   - Offline: everything can be chosen; Send says it needs a connection.
//   - Not set up (no backend here, or one with nowhere to keep reports):
//     the sheet says so instead of offering a form it can't send, and still
//     offers Block.
//   - While it holds a draft (a reason or a note, not yet sent) the overlay
//     is busy (app/overlays.js#setOverlayBusy), so an app update waits.
//
// A target the viewer may not report (their own, or one without a record)
// closes at once, so the overlay never holds the others back.
import { useEffect, useId, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { AlertIcon, Button, ChoiceCard, ChoiceGroup, Icons, PrivacyNote, ResponsiveSheet, TextArea } from '../../ui'
import { getOverlays, setOverlayBusy } from '../../app/overlays.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { REPORT_DETAILS_MAX, REPORT_REASONS, reportingEnabled, submitReport } from '../../services/reportService.js'
import { FAILURE_WORDS, canReportTarget, personWords, reportDetail, reportDraftKey, reportFailure, reportSubject, reportTitle } from '../../utils/moderation.js'
import { blockLine, blockWithUndo } from './block.js'
import s from './ReportSheet.module.css'

const PRIVATE = 'Reports go to the app’s moderators, not to a public record. Nobody is told who reported them.'

// An unsent report kept across a sign-in (never anything but this tab's).
function readDraft(key) {
  if (!key) return null
  try {
    const d = JSON.parse(sessionStorage.getItem(key) || 'null')
    return d && typeof d === 'object' ? d : null
  } catch {
    return null
  }
}
function writeDraft(key, draft) {
  if (!key) return
  try {
    if (draft) sessionStorage.setItem(key, JSON.stringify(draft))
    else sessionStorage.removeItem(key)
  } catch {}
}

// What the scrolling box `ref` sits in (the sheet's body) holds out of view:
// `{ above, below }`, above once it is scrolled, below until it reaches the
// end. Watches scrolling and either box changing size (a state line, the
// window, the note pulled taller).
const NOTHING_HIDDEN = { above: false, below: false }
function useHiddenParts(ref) {
  const [hidden, setHidden] = useState(NOTHING_HIDDEN)
  useLayoutEffect(() => {
    const inner = ref.current
    let box = inner?.parentElement
    while (box && !/(auto|scroll)/.test(getComputedStyle(box).overflowY)) box = box.parentElement
    if (!inner || !box) return undefined
    const update = () => {
      const above = box.scrollTop > 1
      const below = box.scrollHeight - box.scrollTop - box.clientHeight > 1
      setHidden((h) => (h.above === above && h.below === below ? h : { above, below }))
    }
    update()
    box.addEventListener('scroll', update, { passive: true })
    const watch = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(update)
    watch?.observe(box)
    watch?.observe(inner)
    return () => {
      box.removeEventListener('scroll', update)
      watch?.disconnect()
    }
  }, [ref])
  return hidden
}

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
  const { oauthClient, session, login } = useAuth()
  const { online } = useSync()
  const { blocks } = useTrackers()
  const offline = online === false
  const draftKey = reportDraftKey(target)
  const [kept] = useState(() => readDraft(draftKey))
  const [reason, setReason] = useState(() => (REPORT_REASONS.some((r) => r.value === kept?.reason) ? kept.reason : ''))
  const [details, setDetails] = useState(() => (typeof kept?.details === 'string' ? kept.details.slice(0, REPORT_DETAILS_MAX) : ''))
  const [busy, setBusy] = useState(false)
  const [sent, setSent] = useState(false)
  const [failure, setFailure] = useState(null) // reportFailure(): what the last send ran into
  const [askReason, setAskReason] = useState(false)
  const reasonsRef = useRef(null)
  const formRef = useRef(null)
  const problemRef = useRef(null)
  const doneRef = useRef(null)
  const closeRef = useRef(null)
  const sentId = useId()
  const errorId = useId()
  const askId = useId()

  const unavailable = !reportingEnabled || failure === 'unavailable'
  const blocked = (blocks || []).some((b) => b.value?.subject === target.did)
  const person = { did: target.did, handle: target.handle, name: target.name }

  // The overlay this sheet draws (OverlayHost hands it the payload, not the
  // id): busy while it holds a draft a reload would lose.
  const overlayId = useMemo(() => getOverlays().open.find((o) => o.kind === 'report' && o.payload?.target === target)?.id || null, [target])
  const holding = !sent && !unavailable && (!!reason || !!details.trim())
  useEffect(() => {
    if (overlayId) setOverlayBusy(overlayId, holding)
  }, [overlayId, holding])

  // Sent: the form goes, so focus moves to Done (which reads the thanks).
  useEffect(() => {
    if (sent) doneRef.current?.focus()
  }, [sent])
  // A send that finds nowhere to keep reports swaps the form for that news,
  // taking Send with it: focus moves to Close.
  useEffect(() => {
    if (failure === 'unavailable') closeRef.current?.focus()
  }, [failure])
  // A send that failed says so at the top of the body: bring it into view.
  useEffect(() => {
    if (failure && failure !== 'unavailable') problemRef.current?.scrollIntoView?.({ block: 'nearest' })
  }, [failure])
  const hidden = useHiddenParts(formRef)

  // Leaving (Cancel, Esc, the close button, Done) drops a kept draft; only a
  // sign-in keeps one.
  const close = () => {
    writeDraft(draftKey, null)
    onClose()
  }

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
      writeDraft(draftKey, null)
      setSent(true)
    } catch (err) {
      setFailure(reportFailure(err, { online: typeof navigator === 'undefined' ? true : navigator.onLine }))
    } finally {
      setBusy(false)
    }
  }

  // Sign in again, keeping what was chosen for this report until it's back.
  const signIn = () => {
    writeDraft(draftKey, { reason, details })
    try {
      login(session?.handle || session?.did)
    } catch (e) {
      pushToast(e?.message || 'Couldn’t start signing in.', 'error')
    }
  }

  // The sheet closes and the toast's Undo takes focus (block.js), since
  // what the sheet opened from usually goes with their content.
  const block = () => {
    close()
    blockWithUndo(person)
  }
  // Block sits in the body, never the foot: the foot's one primary is Send or Done.
  const blockOffer = !blocked && (
    <div className={s.block}>
      <div>
        <Button variant="secondary" size="sm" onClick={block}>
          {`Block ${personWords(person)}`}
        </Button>
      </div>
      <p className={s.note}>{blockLine(target.did)}</p>
    </div>
  )

  if (sent) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={close}
        title="Report sent"
        footer={
          <Button ref={doneRef} full onClick={close} aria-describedby={sentId}>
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

  const detail = reportDetail(target)

  if (unavailable) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={close}
        title={reportTitle(target)}
        description={detail || undefined}
        footer={
          <Button ref={closeRef} full variant="secondary" onClick={close}>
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
  // A lapsed sign-in: the foot's primary signs in (one button, so focus stays).
  const lapsed = problem === 'signed-out'
  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title={reportTitle(target)}
      description={
        <>
          {detail && <span className={s.which}>{detail}</span>}
          {/* A space between the two lines, so the description reads as two phrases. */}
          {detail && ' '}
          <PrivacyNote as="span" kind="off-profile" size="md" className={s.private}>
            {PRIVATE}
          </PrivacyNote>
        </>
      }
      footer={
        <>
          <Button variant="secondary" onClick={close}>
            Cancel
          </Button>
          <Button
            full
            busy={busy}
            busyLabel="Sending the report"
            aria-disabled={offline || undefined}
            aria-describedby={problem ? errorId : undefined}
            onClick={lapsed ? signIn : send}
          >
            {lapsed ? 'Sign in' : 'Send report'}
          </Button>
        </>
      }
    >
      <div ref={formRef} className={s.body}>
        <div className={s.edgeTop} data-on={hidden.above || undefined} aria-hidden="true" />
        {problem && (
          <div ref={problemRef} className={s.problem}>
            {/* Offline is a state (polite); a send that failed is news (an alert). */}
            <p id={errorId} className={s.error} role={problem === 'offline' ? 'status' : 'alert'}>
              {problem === 'offline' ? <Icons.offline size={16} /> : <AlertIcon />}
              <span>{FAILURE_WORDS[problem] || FAILURE_WORDS.error}</span>
            </p>
          </div>
        )}
        <div ref={reasonsRef} className={s.reasons}>
          <ChoiceGroup
            legend="What’s wrong?"
            value={reason}
            onChange={choose}
            aria-invalid={askReason || undefined}
            aria-describedby={askReason ? askId : undefined}
          >
            {REPORT_REASONS.map((r) => (
              <ChoiceCard key={r.value} value={r.value} title={r.label} description={r.help} required />
            ))}
          </ChoiceGroup>
          {askReason && (
            <p id={askId} className={s.error} role="alert">
              <AlertIcon />
              <span>Choose what’s wrong first.</span>
            </p>
          )}
        </div>
        <TextArea
          label="Anything else"
          note="optional"
          // Two lines, so every state fits a 390x844 phone whole (and the plain form the 1280x800 dialog); it can be pulled taller.
          rows={2}
          className={s.noteField}
          maxLength={REPORT_DETAILS_MAX}
          value={details}
          onChange={(e) => setDetails(e.target.value)}
        />
        <div className={s.edgeFoot} data-on={hidden.below || undefined} aria-hidden="true" />
      </div>
    </ResponsiveSheet>
  )
}
