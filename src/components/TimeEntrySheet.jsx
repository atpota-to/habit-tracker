import { useState, useEffect } from 'react'
import { Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Btn from './grain/Btn.jsx'
import { TextField } from './grain/Field.jsx'
import Select from './grain/Select.jsx'
import Row, { Group } from './grain/Row.jsx'
import { useTrackers, addTimeEntry, editTimeEntry, deleteTimeEntry, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { hmsToSeconds, formatDuration } from '../utils/duration.js'
import { todayLocalDate } from '../services/trackerService.js'

// Manual add / edit for one time session: a date + start time, an hours/minutes
// duration, an optional category and note. Save derives startedAt from the
// LOCAL date+time and endedAt from the duration; the write rides the
// offline-first outbox like every entry. With an `rkey` the sheet edits that
// session in place (and can delete it, with undo).

const two = (n) => String(n).padStart(2, '0')

export default function TimeEntrySheet({ open, uri, rkey, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entry = rkey && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === rkey) : null
  const editing = !!entry
  // Depend on PRESENCE, not identity: a cold deep-link's entry can arrive
  // after open (prefill then), but a background resync swapping array objects
  // mustn't clobber an in-progress edit.
  const hasEntry = !!entry

  const [date, setDate] = useState(() => todayLocalDate())
  const [start, setStart] = useState('')
  const [hours, setHours] = useState('')
  const [minutes, setMinutes] = useState('')
  const [category, setCategory] = useState('')
  const [note, setNote] = useState('')
  const [busy, setBusy] = useState(false)
  // Whether the date/start/duration fields were edited. When editing a session
  // and they weren't, we leave startedAt/endedAt untouched so the stored session
  // keeps its exact seconds (h/m inputs only show whole minutes) — this also lets
  // a sub-minute session be re-saved after only its category/note changed.
  const [timeTouched, setTimeTouched] = useState(false)

  // Prefill on every open: the edited session's fields, or now-ish defaults.
  useEffect(() => {
    if (!open) return
    if (entry) {
      const v = entry.value || {}
      const started = v.startedAt || v.createdAt
      const d = started ? new Date(started) : new Date()
      setDate(v.date || todayLocalDate(d))
      setStart(`${two(d.getHours())}:${two(d.getMinutes())}`)
      const secs = Number(v.value) || 0
      setHours(String(Math.floor(secs / 3600)))
      setMinutes(String(Math.floor((secs % 3600) / 60)))
      setCategory(v.choice || '')
      setNote(v.note || '')
    } else {
      const now = new Date()
      setDate(todayLocalDate())
      setStart(`${two(now.getHours())}:${two(now.getMinutes())}`)
      setHours('')
      setMinutes('')
      setCategory('')
      setNote('')
    }
    setTimeTouched(false)
  }, [open, uri, rkey, hasEntry])

  useEffect(() => {
    if (open) return
    // Reset AFTER the close animation, so the exiting panel keeps its content.
    const t = setTimeout(() => setBusy(false), 350)
    return () => clearTimeout(t)
  }, [open])

  const categories = tracker?.value?.categories || []
  // Keep a stale label pickable when editing a session whose category was
  // since removed from the tracker (it keeps its stored label).
  const options = category && !categories.includes(category) ? [category, ...categories] : categories

  const durationSeconds = hmsToSeconds({ hours, minutes })
  // Editing without touching the time fields keeps the stored session intact, so
  // a valid duration isn't required in that case (preserves sub-minute sessions).
  const timeLocked = editing && !timeTouched
  const canSave = !!tracker && !!date && !!start && !busy && (timeLocked || durationSeconds > 0)

  const submit = async () => {
    if (!canSave) return
    setBusy(true)
    try {
      let res
      if (timeLocked) {
        // Category/note only — leave startedAt/endedAt/value/date untouched.
        res = await editTimeEntry(tracker, entry, { category, note })
      } else {
        const startedAt = new Date(`${date}T${start.length === 5 ? `${start}:00` : start}`)
        if (Number.isNaN(startedAt.getTime())) return
        const endedAt = new Date(startedAt.getTime() + durationSeconds * 1000)
        res = editing
          ? await editTimeEntry(tracker, entry, {
              startedAt: startedAt.toISOString(),
              endedAt: endedAt.toISOString(),
              category,
              note,
            })
          : await addTimeEntry(tracker, {
              startedAt: startedAt.toISOString(),
              endedAt: endedAt.toISOString(),
              category,
              note,
              durationSeconds,
            })
      }
      if (res?.ok) {
        pushToast(editing ? 'Session updated' : `Logged ${formatDuration(durationSeconds)}`, 'success', 2000)
        onClose()
      }
    } finally {
      setBusy(false)
    }
  }

  const remove = async () => {
    await deleteTimeEntry(tracker, entry)
    pushToast('Session deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
    onClose()
  }

  const footer = (
    <div className="g-inline">
      {editing && (
        <Btn
          variant="danger"
          iconOnly
          icon={<Trash2 size={18} />}
          onClick={remove}
          disabled={busy}
          ariaLabel="Delete session"
        />
      )}
      <Btn variant="quiet" onClick={onClose} disabled={busy}>
        Cancel
      </Btn>
      <Btn variant="primary" className="g-grow" onClick={submit} disabled={!canSave}>
        {editing ? 'Save session' : 'Add session'}
      </Btn>
    </div>
  )

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={editing ? 'Edit session' : tracker?.value?.name || 'Log time'}
      footer={tracker ? footer : null}
    >
      {tracker && (
        // g-mt-4: the sheet body carries no top padding, so "Date" sat with its
        // cap-height flush on the head's hairline and read as clipped.
        <div className="g-stack g-mt-4">
          <div className="g-cols">
            <TextField
              label="Date"
              type="date"
              value={date}
              onChange={(v) => {
                setDate(v)
                setTimeTouched(true)
              }}
              disabled={busy}
            />
            <TextField
              label="Start"
              type="time"
              value={start}
              onChange={(v) => {
                setStart(v)
                setTimeTouched(true)
              }}
              disabled={busy}
            />
          </div>

          {/* Hours and Minutes hold two characters each. On `.g-cols` (150px
              floor) they dropped to one column at 320px and ate 152px of the
              sheet; `.g-cols-3`'s 136px floor keeps them paired at every width. */}
          <div className="g-cols-3">
            <TextField
              label="Hours"
              type="number"
              inputMode="numeric"
              min="0"
              placeholder="0"
              value={hours}
              onChange={(v) => {
                setHours(v)
                setTimeTouched(true)
              }}
              disabled={busy}
            />
            <TextField
              label="Minutes"
              type="number"
              inputMode="numeric"
              min="0"
              placeholder="0"
              value={minutes}
              onChange={(v) => {
                setMinutes(v)
                setTimeTouched(true)
              }}
              disabled={busy}
            />
          </div>

          {/* derived — the one place a value reads in the accent. Unset speaks
              the verb in the quiet voice, never a placeholder dash. */}
          <Group>
            <Row
              label="Duration"
              value={durationSeconds > 0 ? formatDuration(durationSeconds) : 'Enter hours or minutes'}
              tone={durationSeconds > 0 ? 'accent' : 'quiet'}
            />
          </Group>

          {options.length > 0 && (
            <Select
              label="Category"
              value={category}
              onChange={setCategory}
              disabled={busy}
              options={[{ value: '', label: 'No category' }, ...options.map((c) => ({ value: c, label: c }))]}
            />
          )}

          <TextField
            label="Note"
            placeholder="What was this session?"
            multiline
            rows={2}
            value={note}
            onChange={setNote}
            maxLength={3000}
            disabled={busy}
          />
        </div>
      )}
    </Sheet>
  )
}
