// The board's moderation sheets (D-61): a status with a note, for its owner
// and moderators, and who moderates, for its owner alone.
//
//   StatusSheet      the nine states as one select, and an optional note
//                    shown under the status on the feedback's page. Save
//                    writes a new status record; the newest one stands.
//   ModeratorsSheet  the accounts the owner named, each with Remove, and a
//                    handle to add one. A member record in the owner's repo
//                    is what makes a moderator, and it is public.
import { useId, useState } from 'react'
import { Avatar, Button, Field, FieldLabel, List, ListRow, ResponsiveSheet, Select, TextArea } from '../../ui'
import { FEEDBACK_LIMITS } from '../../constants/feedback.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { resolveSignInIdentity } from '../../services/identityService.js'
import { addModerator, removeModerator, setStatus } from '../../state/feedbackStore.js'
import { pushToast } from '../../state/toastStore.js'
import { FEEDBACK_COPY, FEEDBACK_STATES, noteProblem, stateOf, writeWords } from '../../utils/feedback.js'
import { IdentityNotFoundError } from '../../utils/signInIdentity.js'
import { sayFailure } from './parts.jsx'
import s from './Feedback.module.css'

const STATE_OPTIONS = FEEDBACK_STATES.map((st) => ({ value: st.value, label: st.label }))

export function StatusSheet({ open, onClose, item, guard }) {
  const COPY = FEEDBACK_COPY.status
  const [state, setState] = useState(item?.state || 'open')
  const [note, setNote] = useState(item?.status?.note || '')
  const [busy, setBusy] = useState(false)
  const labelId = useId()
  const selectId = useId()
  const long = noteProblem(note)

  const save = async () => {
    if (busy || long || !item) return
    setBusy(true)
    const res = await guard(() => setStatus(item.uri, state, note))
    setBusy(false)
    if (!res?.ok) {
      if (res?.asked) onClose()
      return sayFailure(res, COPY.failed)
    }
    onClose()
    pushToast(stateOf(state)?.said || 'Saved.', 'info')
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={COPY.title}
      description={item?.title}
      footer={
        <Button full busy={busy} busyLabel="Saving" aria-disabled={long ? true : undefined} onClick={save}>
          {COPY.save}
        </Button>
      }
    >
      <div className={s.sheetBody}>
        <div>
          <FieldLabel id={labelId} htmlFor={selectId}>
            {COPY.legend}
          </FieldLabel>
          <Select id={selectId} aria-labelledby={labelId} look="field" value={state} options={STATE_OPTIONS} onChange={setState} />
        </div>
        <TextArea label={COPY.note} note={COPY.noteNote} hint={COPY.noteHint} rows={3} maxLength={FEEDBACK_LIMITS.note} value={note} onChange={(e) => setNote(e.target.value)} />
      </div>
    </ResponsiveSheet>
  )
}

export function ModeratorsSheet({ open, onClose, members, me, guard }) {
  const COPY = FEEDBACK_COPY.moderators
  const listId = useId()
  const [handle, setHandle] = useState('')
  const [busy, setBusy] = useState(false)
  const [problem, setProblem] = useState('')
  const profiles = useProfiles(members.map((m) => m.did))
  const byDid = new Map((profiles || []).map((p) => [p.did, p]))

  const add = async () => {
    const typed = handle.trim().replace(/^@/, '')
    if (!typed || busy) return
    setBusy(true)
    setProblem('')
    let who
    try {
      who = await resolveSignInIdentity(typed)
    } catch (e) {
      setBusy(false)
      return setProblem(e instanceof IdentityNotFoundError ? COPY.unknown : 'Couldn’t look that up. Check the connection and try again.')
    }
    if (who.did === me) {
      setBusy(false)
      return setProblem(COPY.self)
    }
    if (members.some((m) => m.did === who.did)) {
      setBusy(false)
      return setProblem(COPY.already)
    }
    const res = await guard(() => addModerator(who.did))
    setBusy(false)
    if (!res?.ok) {
      if (res?.asked) return onClose()
      return setProblem(writeWords(res?.error, COPY.failed))
    }
    setHandle('')
    pushToast(COPY.added, 'info')
  }

  const remove = async (did) => {
    const res = await guard(() => removeModerator(did))
    if (res?.ok) pushToast(COPY.removed, 'info')
    else if (res?.asked) onClose()
    else sayFailure(res, COPY.failed)
  }

  return (
    <ResponsiveSheet open={open} onClose={onClose} title={COPY.title} description={COPY.line}>
      <div className={s.sheetBody}>
        {members.length ? (
          <>
            <h3 id={listId} className="sr">
              {members.length === 1 ? 'One moderator' : `${members.length} moderators`}
            </h3>
            <List labelledBy={listId}>
              {members.map((m) => {
                const p = byDid.get(m.did)
                const name = p?.displayName || (p?.handle ? `@${p.handle}` : m.did)
                return (
                  <ListRow
                    key={m.did}
                    title={name}
                    subtitle={p?.displayName && p?.handle ? `@${p.handle}` : undefined}
                    leading={<Avatar name={p?.displayName || p?.handle || ''} src={p?.avatar || undefined} size={40} />}
                    trailing={
                      <Button variant="secondary" size="sm" aria-label={`${COPY.remove} ${name}`} onClick={() => remove(m.did)}>
                        {COPY.remove}
                      </Button>
                    }
                  />
                )
              })}
            </List>
          </>
        ) : (
          <p className={s.sheetNote}>{COPY.none}</p>
        )}
        <form
          className={s.addRow}
          onSubmit={(e) => {
            e.preventDefault()
            add()
          }}
        >
          <Field
            label={COPY.field}
            value={handle}
            autoCapitalize="none"
            autoCorrect="off"
            spellCheck={false}
            autoComplete="off"
            error={problem || undefined}
            onChange={(e) => {
              setHandle(e.target.value)
              setProblem('')
            }}
          />
          <Button type="submit" variant="secondary" size="sm" busy={busy} busyLabel="Adding" aria-disabled={!handle.trim() || undefined}>
            {COPY.add}
          </Button>
        </form>
      </div>
    </ResponsiveSheet>
  )
}
