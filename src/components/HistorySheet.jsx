import { useState, useEffect } from 'react'
import { Check, Pencil, Trash2, ArrowLeft, X } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import { kindStyle } from '../constants/kinds.js'
import { useTrackers, editEntry, clearDay } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum, dayLabel, timeLabel } from '../utils/format.js'
import { habitTarget } from '../utils/metrics.js'
import { hasConnection } from '../utils/connection.js'

const round3 = (n) => Math.round(n * 1000) / 1000

// How the day's stored value reads, matching the timeline/detail badges.
function ValueBadge({ kind, value, scale, unit }) {
  if (kind === 'habit') {
    return value ? <span className="feed-val success">Done{value > 1 ? ` ×${value}` : ''}</span> : <span className="feed-val miss">Missed</span>
  }
  return (
    <span className="feed-val">
      {formatNum(round3(fromStored(value || 0, scale)))}
      {unit ? ` ${unit}` : ''}
    </span>
  )
}

// Inline editor for a single datapoint. Numeric trackers (and counted habits)
// get a number field; a yes/no habit gets a Done/Missed toggle. All kinds can
// attach/clear a note. Save writes through the offline-first store.
function EditRow({ tracker, entry, onDone }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const kind = tracker.kind
  const counted = kind === 'habit' && habitTarget(tracker) > 1
  const numericInput = kind !== 'habit' || counted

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
    const res = await editEntry(tracker, entry.value.date, next, { note })
    if (res?.ok !== false) onDone()
  }

  return (
    <div className="hist-edit stack">
      {numericInput ? (
        <input
          className="log-input tnum"
          type="number"
          inputMode="decimal"
          placeholder={counted ? 'times' : 'value'}
          value={num}
          onChange={(e) => setNum(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && save()}
          autoFocus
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
      <ValueBadge kind={tracker.kind} value={entry.value?.value} scale={scale} unit={v.unit} />
      {readOnly ? null : confirming ? (
        <div className="hist-actions">
          <button className="btn btn-icon btn-ghost" onClick={onCancelConfirm} aria-label="Cancel delete">
            <X size={16} />
          </button>
          <button className="btn btn-icon danger-text" style={{ borderColor: 'var(--color-negative)' }} onClick={onConfirmDelete} aria-label="Confirm delete">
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
// editable and deletable in place. Reachable from the tracker detail sheet.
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

  return (
    <Sheet open={open} onClose={onClose} title={tracker ? `${tracker.value?.name || 'Tracker'} · History` : 'History'}>
      {tracker && (
        <div className="stack gap-16" style={kindStyle(tracker.kind)}>
          <button className="btn btn-ghost" style={{ alignSelf: 'flex-start' }} onClick={() => openDetail(tracker.uri)}>
            <ArrowLeft size={16} /> Back to tracker
          </button>
          {readOnly && rows.length > 0 && (
            <p className="tiny muted" style={{ margin: 0 }}>
              Auto-tracked from {tracker.value.connection.collection} — this history is read-only.
            </p>
          )}
          {rows.length === 0 ? (
            <div className="muted small" style={{ padding: '24px 0', textAlign: 'center' }}>
              No logs yet.
            </div>
          ) : (
            <div className="hist-list">
              {rows.map((entry) => {
                const date = entry.value?.date
                return (
                  <HistoryItem
                    key={entry.rkey || date}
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
              })}
            </div>
          )}
        </div>
      )}
    </Sheet>
  )
}
