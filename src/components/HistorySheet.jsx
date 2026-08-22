import { useState, useEffect } from 'react'
import { ArrowLeft, CalendarPlus, Trash2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import SwipeRow from './SwipeRow.jsx'
import Btn from './grain/Btn.jsx'
import Banner from './grain/Banner.jsx'
import Field, { TextField } from './grain/Field.jsx'
import EmptyState from './grain/EmptyState.jsx'
import Row, { Group } from './grain/Row.jsx'
import { inputMethodOf, usesTidRkey } from '../constants/kinds.js'
import { useTrackers, editDay, clearDay, logNumber, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { openDetail } from '../state/uiStore.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum, dayLabel, timeLabel } from '../utils/format.js'
import { hasConnection } from '../utils/connection.js'
import { todayLocalDate } from '../services/trackerService.js'

const round3 = (n) => Math.round(n * 1000) / 1000

// How the day's stored value reads, matching the timeline/detail rows. A toggle
// Number renders Done/Missed; every other Number input renders the value.
function valueText(input, value, scale, unit) {
  if (input === 'toggle') return value >= 1 ? 'Done' : 'Missed'
  return `${formatNum(round3(fromStored(value || 0, scale)))}${unit ? ` ${unit}` : ''}`
}
const valueTone = (input, value) => (input === 'toggle' && !(value >= 1) ? 'quiet' : 'ink')

// Which input a tracker's day-value needs: a number field for measurement /
// counter / rating Numbers, or a Done/Missed choice for a yes/no Number.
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
        <TextField
          label="Value"
          type="number"
          inputMode="decimal"
          placeholder="value"
          value={num}
          onChange={setNum}
          onKeyDown={(e) => e.key === 'Enter' && onSubmit()}
          autoFocus={autoFocus}
        />
      ) : (
        <Field label="Value">
          <Segmented
            value={done}
            onChange={setDone}
            ariaLabel="Value"
            options={[
              { value: 'missed', label: 'Missed' },
              { value: 'done', label: 'Done' },
            ]}
          />
        </Field>
      )}
      <TextField label="Note" placeholder="Optional" value={note} onChange={setNote} />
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
    <div className="g-stack g-mt-3 g-mb-4">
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
      <div className="g-inline">
        <Btn variant="quiet" className="g-grow" onClick={onDone}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={save}>
          Save
        </Btn>
      </div>
    </div>
  )
}

// Log a value for a day that has no entry yet (missed days aren't rows, so the
// inline editor can't reach them). Same controls as EditRow; writes through
// logNumber's deterministic per-day rkey, so it's a plain upsert. The trigger
// is the sheet's footer button (§F.2 — the single primary action lives at the
// thumb, not as a chip above the rows); this form expands in the body.
function AddPastDay({ tracker, entries, onClose }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const numericInput = numericInputFor(tracker)

  const [date, setDate] = useState('')
  const [num, setNum] = useState('')
  const [done, setDone] = useState('done')
  const [note, setNote] = useState('')
  useEffect(() => {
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
      setDate('')
      setNum('')
      setNote('')
      onClose()
    }
  }

  return (
    <div className="g-stack">
      <TextField
        label="Day"
        type="date"
        max={today}
        value={date}
        onChange={setDate}
        error={taken ? 'That day is already logged. Edit its row below.' : undefined}
      />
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
      <div className="g-inline">
        <Btn variant="quiet" className="g-grow" onClick={onClose}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={save} disabled={!canSave}>
          Save
        </Btn>
      </div>
    </div>
  )
}

// The full log-history sheet for one tracker: every datapoint newest-first, each
// editable and deletable in place (tap to expand and edit, or swipe the row left
// for Delete). Reachable from the tracker detail sheet — only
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
  const [adding, setAdding] = useState(false) // the footer button expands AddPastDay in the body
  useEffect(() => {
    setEditDate(null)
    setConfirmDate(null)
    setAdding(false)
  }, [uri, open])

  const remove = async (date, entry) => {
    setConfirmDate(null)
    await clearDay(tracker, date)
    pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
  }

  // Going back to the tracker is CHROME, not content. As a 56px quiet button at
  // the top of the body it read as the sheet's first row and sat beside the head's
  // own close X — two navigation controls, one of them dressed as content.
  const backAction = tracker && (
    <Btn
      iconOnly
      size="sm"
      variant="quiet"
      icon={<ArrowLeft size={18} />}
      ariaLabel="Back to tracker"
      onClick={() => openDetail(tracker.uri)}
    />
  )

  // Time/List/Dataset entries are timestamped records (sessions/pages/rows)
  // living on the tracker's own timeline (the detail sheet); this per-day
  // sheet doesn't apply to them.
  if (tracker && usesTidRkey(tracker)) {
    return (
      <Sheet
        open={open}
        onClose={onClose}
        title={`${tracker.value?.name || 'Tracker'} · History`}
        headerActions={backAction}
      >
        <div className="g-stack">
          <p className="g-lede">
            These entries live on the tracker’s own timeline — open it to read, edit, or delete them.
          </p>
          <div className="g-inline">
            <Btn icon={<ArrowLeft size={16} />} onClick={() => openDetail(tracker.uri)}>
              Back to the timeline
            </Btn>
          </div>
        </div>
      </Sheet>
    )
  }

  const input = tracker ? inputMethodOf(tracker) : null
  const scale = tracker?.value?.scale || 0
  const unit = tracker?.value?.unit

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={tracker ? `${tracker.value?.name || 'Tracker'} · History` : 'History'}
      headerActions={backAction}
      // The sheet's one create action lives in the sticky footer at the thumb,
      // like every sibling sheet's primary — not as a chip above the rows. It
      // holds while the form is open above; the form's own Cancel/Save close it.
      footer={
        tracker && !readOnly ? (
          <Btn
            variant="primary"
            block
            icon={<CalendarPlus size={16} />}
            onClick={() => setAdding(true)}
            disabled={adding}
          >
            Log a past day
          </Btn>
        ) : null
      }
    >
      {tracker && (
        <div className="g-stack">
          {readOnly && rows.length > 0 && (
            <Banner>Auto-tracked from {tracker.value.connection.collection} — this history is read-only.</Banner>
          )}
          {!readOnly && adding && <AddPastDay tracker={tracker} entries={entries} onClose={() => setAdding(false)} />}
          {rows.length === 0 ? (
            // `bare`: the head already says History. A caps "NO LOGS YET" under
            // it is the same sentence twice.
            <EmptyState bare>Nothing logged yet. Days you log show up here, newest first.</EmptyState>
          ) : (
            <Group>
              {rows.map((entry, i) => {
                const date = entry.value?.date
                const key = entry.rkey || date
                // A SwipeRow wrapper sits between .g-group and its row, so the
                // group's `> :last-child` rule can't close the run — the last
                // row drops its own hairline instead.
                const last = i === rows.length - 1
                // The sub-line used to open with the raw ISO date — "Today /
                // 2026-07-28 · logged 9:00 AM" — restating in machine voice the
                // day the label directly above it already names.
                const sub =
                  [
                    entry.value?.createdAt ? `logged ${timeLabel(entry.value.createdAt)}` : null,
                    entry.value?.note || null,
                  ]
                    .filter(Boolean)
                    .join(' · ') || undefined

                // Expanded: edit the day in place, or delete it (two-tap).
                if (!readOnly && editDate === date) {
                  return (
                    <div key={key}>
                      <Row units={2} label={dayLabel(date)} sub={sub} value="Editing" tone="quiet" />
                      <EditRow tracker={tracker} entry={entry} onDone={() => setEditDate(null)} />
                      <div className="g-inline g-mb-4">
                        {confirmDate === date ? (
                          <>
                            <Btn variant="quiet" className="g-grow" onClick={() => setConfirmDate(null)}>
                              Keep
                            </Btn>
                            <Btn variant="danger" className="g-grow" onClick={() => remove(date, entry)}>
                              Confirm delete
                            </Btn>
                          </>
                        ) : (
                          <Btn
                            variant="danger"
                            icon={<Trash2 size={15} />}
                            onClick={() => setConfirmDate(date)}
                            ariaLabel={`Delete ${dayLabel(date)}`}
                          >
                            Delete this day
                          </Btn>
                        )}
                      </div>
                    </div>
                  )
                }

                const row = (
                  <Row
                    key={key}
                    units={2}
                    bare={last}
                    label={dayLabel(date)}
                    sub={sub}
                    value={valueText(input, entry.value?.value, scale, unit)}
                    tone={valueTone(input, entry.value?.value)}
                    onPress={
                      readOnly
                        ? undefined
                        : () => {
                            setConfirmDate(null)
                            setEditDate(date)
                          }
                    }
                    chevron={!readOnly}
                  />
                )

                // Auto-tracked history is read-only — no gesture, no button.
                if (readOnly) return row
                return (
                  <SwipeRow
                    key={key}
                    actions={[
                      {
                        icon: <Trash2 size={16} />,
                        label: 'Delete',
                        danger: true,
                        onAction: () => remove(date, entry),
                      },
                    ]}
                  >
                    {row}
                  </SwipeRow>
                )
              })}
            </Group>
          )}
        </div>
      )}
    </Sheet>
  )
}
