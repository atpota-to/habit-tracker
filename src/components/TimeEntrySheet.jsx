import { useState, useEffect } from 'react'
import { Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { useTrackers, addTimeEntry, editTimeEntry, deleteTimeEntry, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateStyle } from '../constants/kinds.js'
import { hmsToSeconds, formatDuration } from '../utils/duration.js'
import { todayLocalDate } from '../services/trackerService.js'

// Manual add / edit for one time session: a date + start time, a mono
// hours/minutes duration, an optional category and note. Save derives
// startedAt from the LOCAL date+time and endedAt from the duration; the write
// rides the offline-first outbox like every entry. With an `rkey` the sheet
// edits that session in place (and can delete it, with undo).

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
    <>
      {editing && (
        <button className="btn btn-lg btn-ghost danger-text" onClick={remove} disabled={busy} aria-label="Delete session">
          <Trash2 size={18} />
        </button>
      )}
      <button className="btn btn-lg btn-ghost" onClick={onClose} disabled={busy}>
        Cancel
      </button>
      <button className="btn btn-primary btn-lg grow" onClick={submit} disabled={!canSave}>
        {editing ? 'Save session' : 'Add session'}
      </button>
    </>
  )

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={editing ? 'Edit session' : tracker?.value?.name || 'Log time'}
      footer={tracker ? footer : null}
    >
      {tracker && (
        <div className="stack gap-16" style={substrateStyle('time')}>
          <div className="time-entry-row">
            <div className="field grow">
              <label>Date</label>
              <input className="input time-entry-input" type="date" value={date} onChange={(e) => { setDate(e.target.value); setTimeTouched(true) }} disabled={busy} />
            </div>
            <div className="field grow">
              <label>Start</label>
              <input className="input time-entry-input" type="time" value={start} onChange={(e) => { setStart(e.target.value); setTimeTouched(true) }} disabled={busy} />
            </div>
          </div>
          <div className="field">
            <label>Duration</label>
            <div className="time-entry-dur">
              <div className="time-entry-dur-field">
                <input
                  className="input time-entry-input"
                  type="number"
                  inputMode="numeric"
                  min="0"
                  placeholder="0"
                  value={hours}
                  onChange={(e) => { setHours(e.target.value); setTimeTouched(true) }}
                  aria-label="Hours"
                  disabled={busy}
                />
                <span className="time-entry-unit">h</span>
              </div>
              <div className="time-entry-dur-field">
                <input
                  className="input time-entry-input"
                  type="number"
                  inputMode="numeric"
                  min="0"
                  placeholder="0"
                  value={minutes}
                  onChange={(e) => { setMinutes(e.target.value); setTimeTouched(true) }}
                  aria-label="Minutes"
                  disabled={busy}
                />
                <span className="time-entry-unit">m</span>
              </div>
              <span className="time-entry-total tnum">{durationSeconds > 0 ? formatDuration(durationSeconds) : '—'}</span>
            </div>
          </div>
          {options.length > 0 && (
            <div className="field">
              <label>Category</label>
              <select className="input log-select" value={category} onChange={(e) => setCategory(e.target.value)} disabled={busy}>
                <option value="">No category</option>
                {options.map((c) => (
                  <option key={c} value={c}>
                    {c}
                  </option>
                ))}
              </select>
            </div>
          )}
          <div className="field">
            <label>Note (optional)</label>
            <textarea
              className="textarea"
              rows={2}
              value={note}
              onChange={(e) => setNote(e.target.value)}
              placeholder="What was this session?"
              maxLength={3000}
              disabled={busy}
            />
          </div>
        </div>
      )}
    </Sheet>
  )
}
