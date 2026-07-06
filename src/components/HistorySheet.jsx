import { useState, useEffect } from 'react'
import { Check, Pencil, Trash2, ArrowLeft, X, CalendarPlus } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import SwipeRow from './SwipeRow.jsx'
import { substrateStyle, substrateOf, inputMethodOf, usesTidRkey } from '../constants/kinds.js'
import { useTrackers, editDay, clearDay, logNumber, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { openDetail } from '../state/uiStore.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum, dayLabel, timeLabel } from '../utils/format.js'
import { hasConnection } from '../utils/connection.js'
import { todayLocalDate } from '../services/trackerService.js'

const round3 = (n) => Math.round(n * 1000) / 1000

// How the day's stored value reads, matching the timeline/detail badges. A
// toggle Number renders Done/Missed; every other Number input renders the value.
function ValueBadge({ input, value, scale, unit }) {
  if (input === 'toggle') {
    return value >= 1 ? <span className="feed-val success">Done</span> : <span className="feed-val miss">Missed</span>
  }
  return (
    <span className="feed-val">
      {formatNum(round3(fromStored(value || 0, scale)))}
      {unit ? ` ${unit}` : ''}
    </span>
  )
}

// Which input a tracker's day-value needs: a number field for measurement /
// counter / rating / timer Numbers, or a Done/Missed toggle for a yes/no Number.
function numericInputFor(tracker) {
  return inputMethodOf(tracker) !== 'toggle'
}

// The shared value + note fields for one day's datapoint — used by both the
// inline row editor and the log-a-past-day form so their input semantics can't
// drift apart. Value/note state lives in the caller.
function EntryValueFields({ tracker, num, setNum, done, setDone, note, setNote, onSubmit, autoFocus }) {
  const numericInput = numericInputFor(tracker)
  return (
    <>
      {numericInput ? (
        <input
          className="log-input tnum"
          type="number"
          inputMode="decimal"
          placeholder="value"
          value={num}
          onChange={(e) => setNum(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && onSubmit()}
          autoFocus={autoFocus}
        />
      ) : (
        <Segmented
          value={done}
          onChange={setDone}
          options={[
            { value: 'missed', label: 'Missed' },
            { value: 'done', label: 'Done' },
          ]}
        />
      )}
      <input className="input" placeholder="Add a note (optional)" value={note} onChange={(e) => setNote(e.target.value)} />
    </>
  )
}

// Inline editor for a single existing datapoint. Save writes through the
// offline-first store, keeping the entry on its original date.
function EditRow({ tracker, entry, onDone }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const numericInput = numericInputFor(tracker)

  const stored = entry.value?.value || 0
  const [num, setNum] = useState(() => (numericInput ? String(round3(fromStored(stored, scale))) : ''))
  const [done, setDone] = useState(() => (stored ? 'done' : 'missed'))
  const [note, setNote] = useState(entry.value?.note || '')

  const save = async () => {
    let next
    if (numericInput) {
      const n = Number(num)
      if (num === '' || Number.isNaN(n)) return
      next = toStored(n, scale)
    } else {
      next = done === 'done' ? 1 : 0
    }
    const res = await editDay(tracker, entry.value.date, next, { note })
    if (res?.ok !== false) onDone()
  }

  return (
    <div className="hist-edit stack">
      <EntryValueFields
        tracker={tracker}
        num={num}
        setNum={setNum}
        done={done}
        setDone={setDone}
        note={note}
        setNote={setNote}
        onSubmit={save}
        autoFocus
      />
      <div className="row" style={{ gap: 8 }}>
        <button className="btn grow" onClick={onDone}>
          Cancel
        </button>
        <button className="btn btn-primary grow" onClick={save}>
          Save
        </button>
      </div>
    </div>
  )
}

// Log a value for a day that has no entry yet (missed days aren't rows, so the
// inline editor can't reach them). Same controls as EditRow; writes through
// logNumber's deterministic per-day rkey, so it's a plain upsert.
function AddPastDay({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const numericInput = numericInputFor(tracker)

  const [open, setOpen] = useState(false)
  const [date, setDate] = useState('')
  const [num, setNum] = useState('')
  const [done, setDone] = useState('done')
  const [note, setNote] = useState('')
  useEffect(() => {
    setOpen(false)
    setDate('')
    setNum('')
    setDone('done')
    setNote('')
  }, [tracker.uri])

  const today = todayLocalDate()
  const taken = !!date && entries.some((e) => e.value?.date === date)
  const valueOk = numericInput ? num !== '' && !Number.isNaN(Number(num)) : true
  const canSave = !!date && date <= today && !taken && valueOk

  const save = async () => {
    if (!canSave) return
    const value = numericInput ? toStored(Number(num), scale) : done === 'done' ? 1 : 0
    const res = await logNumber(tracker, value, { date, note: note.trim() || undefined })
    if (res?.ok !== false) {
      setOpen(false)
      setDate('')
      setNum('')
      setNote('')
    }
  }

  if (!open) {
    return (
      <button className="chip chip-ghost" style={{ alignSelf: 'flex-start' }} onClick={() => setOpen(true)}>
        <CalendarPlus size={13} /> Log a past day
      </button>
    )
  }
  return (
    <div className="hist-item editing">
      <div className="hist-edit stack">
        <div className="field">
          <label>Day</label>
          <input className="input" type="date" max={today} value={date} onChange={(e) => setDate(e.target.value)} />
          {taken && <p className="tiny muted" style={{ margin: 0 }}>That day is already logged — edit its row below.</p>}
        </div>
        <EntryValueFields
          tracker={tracker}
          num={num}
          setNum={setNum}
          done={done}
          setDone={setDone}
          note={note}
          setNote={setNote}
          onSubmit={save}
        />
        <div className="row" style={{ gap: 8 }}>
          <button className="btn grow" onClick={() => setOpen(false)}>
            Cancel
          </button>
          <button className="btn btn-primary grow" onClick={save} disabled={!canSave}>
            Save
          </button>
        </div>
      </div>
    </div>
  )
}

// One history row: date + logged-at time, the value badge, and edit/delete
// affordances. Editing and delete-confirmation are per-row local state so only
// one row expands at a time.
function HistoryItem({ tracker, entry, readOnly, editing, onEdit, confirming, onDelete, onConfirmDelete, onCancelConfirm, onCancel }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const date = entry.value?.date

  if (editing) {
    return (
      <div className="hist-item editing">
        <div className="row spread" style={{ marginBottom: 8 }}>
          <span className="strong">{dayLabel(date)}</span>
          <span className="tiny muted">Editing</span>
        </div>
        <EditRow tracker={tracker} entry={entry} onDone={onCancel} />
      </div>
    )
  }

  return (
    <div className="hist-item">
      <div className="grow" style={{ minWidth: 0 }}>
        <div className="strong">{dayLabel(date)}</div>
        <div className="tiny muted">
          {date}
          {entry.value?.createdAt ? ` · logged ${timeLabel(entry.value.createdAt)}` : ''}
        </div>
        {entry.value?.note && <div className="small secondary" style={{ marginTop: 2 }}>{entry.value.note}</div>}
      </div>
      <ValueBadge input={inputMethodOf(tracker)} value={entry.value?.value} scale={scale} unit={v.unit} />
      {readOnly ? null : confirming ? (
        <div className="hist-actions">
          <button className="btn btn-icon btn-ghost" onClick={onCancelConfirm} aria-label="Cancel delete">
            <X size={16} />
          </button>
          <button className="btn btn-icon btn-danger" onClick={onConfirmDelete} aria-label="Confirm delete">
            <Check size={16} strokeWidth={3} />
          </button>
        </div>
      ) : (
        <div className="hist-actions">
          <button className="btn btn-icon btn-ghost" onClick={onEdit} aria-label="Edit entry">
            <Pencil size={15} />
          </button>
          <button className="btn btn-icon btn-ghost danger-text" onClick={onDelete} aria-label="Delete entry">
            <Trash2 size={15} />
          </button>
        </div>
      )}
    </div>
  )
}

// The full log-history sheet for one tracker: every datapoint newest-first, each
// editable and deletable in place. Reachable from the tracker detail sheet — only
// Number trackers keep a per-day history (time/list/dataset append many
// TID-keyed entries per day).
export default function HistorySheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  const rows = [...entries].reverse() // stored ascending by date → show newest first
  const readOnly = tracker ? hasConnection(tracker) : false // auto-tracked → view only

  const [editDate, setEditDate] = useState(null)
  const [confirmDate, setConfirmDate] = useState(null)
  useEffect(() => {
    setEditDate(null)
    setConfirmDate(null)
  }, [uri, open])

  const remove = async (date) => {
    await clearDay(tracker, date)
    setConfirmDate(null)
  }

  // Time/List/Dataset entries are timestamped records (sessions/pages/rows)
  // living on the tracker's own timeline (the detail sheet); this per-day
  // sheet doesn't apply to them.
  if (tracker && usesTidRkey(tracker)) {
    return (
      <Sheet open={open} onClose={onClose} title={`${tracker.value?.name || 'Tracker'} · History`}>
        <div className="stack gap-16" style={substrateStyle(substrateOf(tracker))}>
          <button className="btn btn-ghost" style={{ alignSelf: 'flex-start' }} onClick={() => openDetail(tracker.uri)}>
            <ArrowLeft size={16} /> Back to tracker
          </button>
          <p className="muted small" style={{ margin: 0 }}>
            These entries live on the tracker’s own timeline — open it to read, edit, or delete them.
          </p>
        </div>
      </Sheet>
    )
  }

  return (
    <Sheet open={open} onClose={onClose} title={tracker ? `${tracker.value?.name || 'Tracker'} · History` : 'History'}>
      {tracker && (
        <div className="stack gap-16" style={substrateStyle(substrateOf(tracker))}>
          <button className="btn btn-ghost" style={{ alignSelf: 'flex-start' }} onClick={() => openDetail(tracker.uri)}>
            <ArrowLeft size={16} /> Back to tracker
          </button>
          {readOnly && rows.length > 0 && (
            <p className="tiny muted" style={{ margin: 0 }}>
              Auto-tracked from {tracker.value.connection.collection} — this history is read-only.
            </p>
          )}
          {!readOnly && <AddPastDay tracker={tracker} entries={entries} />}
          {rows.length === 0 ? (
            <div className="muted small" style={{ padding: '24px 0', textAlign: 'center' }}>
              No logs yet.
            </div>
          ) : (
            <div className="hist-list">
              {rows.map((entry) => {
                const date = entry.value?.date
                const item = (
                  <HistoryItem
                    tracker={tracker}
                    entry={entry}
                    readOnly={readOnly}
                    editing={editDate === date}
                    onEdit={() => {
                      setConfirmDate(null)
                      setEditDate(date)
                    }}
                    confirming={confirmDate === date}
                    onDelete={() => {
                      setEditDate(null)
                      setConfirmDate(date)
                    }}
                    onConfirmDelete={() => remove(date)}
                    onCancelConfirm={() => setConfirmDate(null)}
                    onCancel={() => setEditDate(null)}
                  />
                )
                // Auto-tracked history is view-only; the inline editor owns the row
                // while a row is expanded for editing — no swipe in either case.
                if (readOnly || editDate === date) return <div key={entry.rkey || date}>{item}</div>
                return (
                  <SwipeRow
                    key={entry.rkey || date}
                    actions={[
                      {
                        icon: <Trash2 size={17} />,
                        label: 'Delete',
                        danger: true,
                        onAction: async () => {
                          setConfirmDate(null)
                          await clearDay(tracker, date)
                          pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
                        },
                      },
                    ]}
                  >
                    {item}
                  </SwipeRow>
                )
              })}
            </div>
          )}
        </div>
      )}
    </Sheet>
  )
}
