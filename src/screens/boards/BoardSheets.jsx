// The board's own sheets (plan P6.8): name a new board or rename one, and
// delete one after a confirm that says what goes with it. Writes go through
// the store (createDashboard, updateDashboard, deleteDashboard), offline
// first. A board is kept in your private space where that can be, else as a
// public record off your profile (D-50): the new-board sheet says which, once.
import { useEffect, useRef, useState } from 'react'
import { Button, Field, PrivacyNote, ResponsiveSheet } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { usePersonalKeeps } from '../../hooks/usePersonalKeeps.js'
import { createDashboard, deleteDashboard, privatePartSpace, updateDashboard, useTrackers } from '../../state/trackerStore.js'
import { BOARD_NAME_MAX, boardName, boardNameError, deleteBoardWords, newBoardNote } from '../../utils/dashboard.js'
import { boardsFullWords } from '../../utils/limits.js'
import LimitNote from '../shared/LimitNote.jsx'
import s from './Boards.module.css'

/**
 * New board or Rename: one field. `dashboard` set renames it.
 * @param {{ open, onClose, dashboard?: object|null, onDone?: (dashboard) => void }} props
 */
export function BoardNameSheet({ open, onClose, dashboard = null, onDone }) {
  const { dashboards, room } = useTrackers()
  const [name, setName] = useState(dashboard ? boardName(dashboard) : '')
  const [tried, setTried] = useState(false)
  const [busy, setBusy] = useState(false)
  const field = useRef(null)
  // Seed once per opening, for that board: a store reload hands out a new
  // board object (a reconnect, coming back to the app), and must not put the
  // stored name back over what is being typed.
  const seedKey = open ? `open|${dashboard?.uri || ''}` : ''
  const seeded = useRef('')
  useEffect(() => {
    if (seeded.current === seedKey) return
    seeded.current = seedKey
    if (!open) return
    setName(dashboard ? boardName(dashboard) : '')
    setTried(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [seedKey])
  // Where the store will put it (createDashboard): the space, once it is made.
  const note = newBoardNote(usePersonalKeeps('dashboard', 'dashboardWidget') && !!privatePartSpace())
  const error = boardNameError(name, dashboards, dashboard?.uri || null)
  // No room for another board (D-43): the sheet says so in place of the form.
  if (!dashboard && !busy && room.boards === 0) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title="New board"
        footer={
          <Button variant="secondary" full onClick={onClose}>
            Close
          </Button>
        }
      >
        <LimitNote>{boardsFullWords(room.limits.boards)}</LimitNote>
      </ResponsiveSheet>
    )
  }
  const save = async () => {
    setTried(true)
    // The field says what is wrong; focus goes to it so it is read out there.
    if (error) {
      field.current?.focus()
      return
    }
    if (busy) return
    setBusy(true)
    try {
      const title = name.trim()
      if (dashboard) {
        await updateDashboard(dashboard, { title })
        onDone?.(dashboard)
      } else {
        const d = await createDashboard({ title })
        onDone?.(d)
      }
      onClose()
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={dashboard ? 'Rename the board' : 'New board'}
      initialFocus={field}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="primary" full busy={busy} busyLabel="Saving" onClick={save}>
            {dashboard ? 'Save' : 'Make the board'}
          </Button>
        </>
      }
    >
      <form
        className={s.form}
        onSubmit={(e) => {
          e.preventDefault()
          save()
        }}
      >
        <Field
          ref={field}
          label="Name"
          placeholder="Weekly review"
          value={name}
          maxLength={BOARD_NAME_MAX}
          onChange={(e) => setName(e.target.value)}
          error={tried && error ? error : undefined}
          autoComplete="off"
          enterKeyHint="done"
          // The press on New board or Rename is the deliberate act (utils/mobileAutofocus.js).
          data-tap-focus=""
        />
        {!dashboard && (
          <PrivacyNote kind={note.kind} notEncrypted={note.kind === 'space' ? SPACE_COPY.notEncrypted : undefined}>
            {note.text}
          </PrivacyNote>
        )}
      </form>
    </ResponsiveSheet>
  )
}

/**
 * Delete a board, after saying what goes with it. `dashboard` is the board as
 * it was when the sheet opened (the screen keeps it, so the sheet can close
 * after the board is gone); `onDone` runs once it is deleted.
 * @param {{ open, onClose, dashboard, count: number, onDone?: () => void }} props
 */
export function DeleteBoardSheet({ open, onClose, dashboard, count = 0, onDone }) {
  const [busy, setBusy] = useState(false)
  if (!dashboard) return null
  const w = deleteBoardWords(dashboard, count)
  const go = async () => {
    if (busy) return
    setBusy(true)
    try {
      await deleteDashboard(dashboard)
      onClose()
      onDone?.()
    } finally {
      setBusy(false)
    }
  }
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={w.title}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="primary" full data-final="" busy={busy} busyLabel="Deleting" onClick={go}>
            Delete the board
          </Button>
        </>
      }
    >
      <p className={s.line}>{w.text}</p>
    </ResponsiveSheet>
  )
}
