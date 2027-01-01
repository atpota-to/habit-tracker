// The feedback form (D-61, spec §6 "Feedback"): send a bug, a suggestion or
// a question, or edit one of your own (`uri`). An app overlay
// (app/overlays.js#openFeedbackForm), so it opens from the board, from a
// piece of feedback's page and from Search and commands, and an app update
// waits while it holds a draft.
//
//   - Kind (the board's own kinds, one), Title, Details (optional). The
//     button says what is missing ("Pick a kind", "Add a title"), as New
//     tracker's does.
//   - Feedback is written to your account, which sign-in doesn't ask for:
//     where this sign-in is known not to have it, the sheet says why and
//     starts the trip to the account's server first, before anything is
//     typed, and comes back to the board with the form open (`?send=1`).
//   - The one public-record sentence sits over the button and never scrolls.
//   - Sent: the sheet closes and a toast says so, with See it. A failure says
//     why over the fields and keeps everything typed.
//   - A board that isn't open, or didn't load, says so instead of a form it
//     couldn't send.
import { useEffect, useMemo, useRef, useState } from 'react'
import { AlertIcon, Button, ChoiceCard, ChoiceGroup, Empty, Field, Icons, Loading, PrivacyNote, ResponsiveSheet, SkeletonText, TextArea } from '../../ui'
import { FEEDBACK_PATH, feedbackItemPath, go } from '../../app/nav.js'
import { getOverlays, setOverlayBusy } from '../../app/overlays.js'
import { FEEDBACK_LIMITS } from '../../constants/feedback.js'
import { useFeedback, useFeedbackAccess } from '../../hooks/useFeedback.js'
import { saveFeedback, sendFeedback } from '../../state/feedbackStore.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { FEEDBACK_COPY, draftOf, draftProblem, sendWords, uriParts, writeWords } from '../../utils/feedback.js'
import s from './Feedback.module.css'

const COPY = FEEDBACK_COPY.form

export default function FeedbackSheet({ open, uri = null, onClose }) {
  const fb = useFeedback()
  const online = useOnline()
  const access = useFeedbackAccess(fb.role, { returnPath: uri ? undefined : `${FEEDBACK_PATH}?send=1` })
  const editing = uri ? fb.items.find((i) => i.uri === uri && i.mine) || null : null
  const [draft, setDraft] = useState(() => (editing ? draftOf(editing) : { kind: null, title: '', body: '' }))
  const [busy, setBusy] = useState(false)
  const [failure, setFailure] = useState('')
  // The host refused a write this sign-in was thought to cover: ask after all.
  const [refused, setRefused] = useState(false)
  const titleRef = useRef(null)
  const problemRef = useRef(null)

  // An edit opened before its record was read fills in once it is.
  const filled = useRef(!!editing || !uri)
  useEffect(() => {
    if (filled.current || !editing) return
    filled.current = true
    setDraft(draftOf(editing))
  }, [editing])

  const started = editing ? draftOf(editing) : null
  const dirty = editing
    ? started.kind !== draft.kind || started.title !== draft.title || started.body !== draft.body
    : !!draft.kind || !!draft.title.trim() || !!draft.body.trim()
  const overlayId = useMemo(() => getOverlays().open.find((o) => o.kind === 'feedback' && (o.payload?.uri ?? null) === uri)?.id || null, [uri])
  useEffect(() => {
    if (overlayId) setOverlayBusy(overlayId, dirty && !busy)
  }, [overlayId, dirty, busy])

  useEffect(() => {
    if (failure) problemRef.current?.scrollIntoView?.({ block: 'nearest' })
  }, [failure])

  const problem = draftProblem(draft, { kinds: fb.kinds })
  const offline = online === false
  const set = (patch) => {
    setDraft((d) => ({ ...d, ...patch }))
    setFailure('')
  }

  const send = async () => {
    if (busy || problem) return
    if (offline) return setFailure(COPY.offline)
    setBusy(true)
    setFailure('')
    const res = editing ? await saveFeedback(editing.uri, draft) : await sendFeedback(draft)
    setBusy(false)
    if (res.ok) {
      onClose()
      if (editing) return pushToast(COPY.saved, 'info')
      const at = uriParts(res.uri)
      return pushToast(COPY.sent, 'info', 6000, at ? { label: 'See it', onAction: () => go(feedbackItemPath(at.did, at.rkey)) } : undefined)
    }
    if (res.error?.code === 'SCOPE_MISSING' && !res.error.base) setRefused(true)
    setFailure(writeWords(res.error, COPY.failed))
  }

  const title = editing || uri ? COPY.editTitle : COPY.newTitle

  // The board itself first: loading, not read, or not open.
  if (fb.status === 'loading' || (uri && !editing && fb.status === 'ready' && fb.refreshing)) {
    return (
      <ResponsiveSheet open={open} onClose={onClose} title={title}>
        <Loading label="Loading feedback">
          <SkeletonText lines={3} />
        </Loading>
      </ResponsiveSheet>
    )
  }
  if (fb.status !== 'ready' || !fb.space || (uri && !editing)) {
    const failed = fb.status !== 'ready'
    const words = failed ? FEEDBACK_COPY.failed : !fb.space ? FEEDBACK_COPY.closed : FEEDBACK_COPY.missing
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title={title}
        footer={
          <Button full variant="secondary" onClick={onClose}>
            Close
          </Button>
        }
      >
        <Empty tone="plain" title={words.title} icon={failed ? <Icons.alert size={22} /> : <Icons.bubble size={22} />}>
          {failed && (fb.status === 'offline' || offline) ? FEEDBACK_COPY.failed.offline : words.line}
        </Empty>
      </ResponsiveSheet>
    )
  }

  // Not allowed yet: say why, and go and ask, before anything is typed.
  if (access.allowed === false && !dirty) {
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

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={title}
      initialFocus={editing ? titleRef : undefined}
      note={<PrivacyNote kind="public">{FEEDBACK_COPY.public}</PrivacyNote>}
      footer={
        refused ? (
          // The trip reloads the page: what is typed here isn't kept.
          <Button full busy={access.asking} onClick={() => access.ask()}>
            {FEEDBACK_COPY.allow.title}
          </Button>
        ) : (
          <Button full busy={busy} busyLabel={editing ? 'Saving' : 'Sending'} aria-disabled={problem ? true : undefined} onClick={send}>
            {sendWords(problem, { editing: !!editing })}
          </Button>
        )
      }
    >
      <form
        className={s.sheetBody}
        onSubmit={(e) => {
          e.preventDefault()
          send()
        }}
      >
        {(failure || access.error) && (
          <p className={s.sheetAlert} role="alert" ref={problemRef}>
            <AlertIcon />
            <span>
              {failure || access.error}
              {refused ? ' Copy what you wrote first: the page reloads on the way.' : ''}
            </span>
          </p>
        )}
        <ChoiceGroup legend={COPY.kind} layout="grid" value={draft.kind || ''} onChange={(kind) => set({ kind })}>
          {fb.kinds.map((k) => (
            <ChoiceCard key={k.value} value={k.value} title={k.label} />
          ))}
        </ChoiceGroup>
        <Field ref={titleRef} label={COPY.title} value={draft.title} maxLength={FEEDBACK_LIMITS.title} autoComplete="off" onChange={(e) => set({ title: e.target.value })} />
        <TextArea
          label={COPY.body}
          note={COPY.bodyNote}
          hint={draft.kind === 'bug' ? COPY.bugHint : undefined}
          rows={5}
          maxLength={FEEDBACK_LIMITS.body}
          value={draft.body}
          onChange={(e) => set({ body: e.target.value })}
        />
      </form>
    </ResponsiveSheet>
  )
}
