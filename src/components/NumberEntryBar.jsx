import { useState, useEffect } from 'react'
import { StickyNote } from 'lucide-react'
import { inputMethodOf } from '../constants/kinds.js'
import { toStored, formatStored } from '../utils/scale.js'
import { logNumber, applyPreset, clearDay, tapToggle } from '../state/trackerStore.js'
import { todayValueScaled, todayState, habitPeriod, habitTarget } from '../utils/metrics.js'
import CounterBar from './CounterBar.jsx'
import RatingBar from './RatingBar.jsx'
import TimerBar from './TimerBar.jsx'

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  const num = formatStored(p.value || 0, scale)
  return `${p.op === 'add' ? '+' : ''}${num}${unit ? ` ${unit}` : ''}`
}

// Footer entry bar for the Number substrate. Dispatches by input method:
//   toggle  → Missed / Done (strict 1/0, habit-flavored)
//   counter → CounterBar (serialized ± stepper)
//   rating  → RatingBar (faces / slider)
//   timer   → TimerBar (stopwatch / manual)
//   value   → number field + quick-log presets (this component)
// Owns the shared optional-note field used by every method. Number-only; the
// parent gates on !connection && !archived before rendering.
export default function NumberEntryBar({ tracker, entries }) {
  const method = inputMethodOf(tracker) || 'value'
  const [note, setNote] = useState('')
  const [noteOpen, setNoteOpen] = useState(false)
  const [numInput, setNumInput] = useState('')
  useEffect(() => {
    setNote('')
    setNoteOpen(false)
    setNumInput('')
  }, [tracker.uri])

  const v = tracker.value || {}
  const scale = v.scale || 0
  const noteVal = note.trim()
  const clearNote = () => {
    setNote('')
    setNoteOpen(false)
  }
  const loggedToday = todayValueScaled(entries) !== undefined

  const noteBar = noteOpen ? (
    <div className="note-bar" key="notebar">
      <input
        className="input grow"
        placeholder="Add a note (optional)"
        value={note}
        onChange={(e) => setNote(e.target.value)}
        onKeyDown={(e) => e.key === 'Escape' && setNoteOpen(false)}
        maxLength={1000}
        autoFocus
      />
    </div>
  ) : null
  const noteToggle = (
    <button
      key="notetoggle"
      type="button"
      className={`btn btn-lg btn-note${noteVal ? ' active' : ''}`}
      onClick={() => setNoteOpen((o) => !o)}
      aria-label={noteOpen ? 'Hide note' : 'Add a note'}
      aria-pressed={noteOpen}
      title="Add a note"
    >
      <StickyNote size={20} />
    </button>
  )
  const clearBtn = loggedToday ? (
    <button key="clear" className="btn btn-lg btn-ghost" onClick={() => clearDay(tracker)}>
      Clear
    </button>
  ) : null

  if (method === 'toggle') {
    const period = habitPeriod(tracker)
    const target = habitTarget(tracker)
    const hit = todayState(entries, period, target) === 'hit'
    const logMissed = async () => {
      const res = await logNumber(tracker, 0, { note: noteVal || undefined })
      if (res?.ok !== false) clearNote()
    }
    const done = async () => {
      const res = await tapToggle(tracker, entries, { note: noteVal || undefined })
      if (res?.ok !== false) clearNote()
    }
    return (
      <>
        {noteBar}
        {clearBtn}
        {noteToggle}
        <button className="btn btn-lg" onClick={logMissed}>
          Missed
        </button>
        <button className={`btn btn-lg grow${hit ? ' btn-primary' : ''}`} onClick={done}>
          {hit ? 'Done ✓' : 'Done'}
        </button>
      </>
    )
  }

  if (method === 'counter') {
    return (
      <>
        {noteBar}
        {clearBtn}
        {noteToggle}
        <CounterBar tracker={tracker} entries={entries} note={noteVal || undefined} onLogged={clearNote} />
      </>
    )
  }

  if (method === 'rating') {
    return (
      <>
        {noteBar}
        {clearBtn}
        {noteToggle}
        <RatingBar tracker={tracker} entries={entries} note={noteVal || undefined} onLogged={clearNote} />
      </>
    )
  }

  if (method === 'timer') {
    return (
      <>
        {noteBar}
        {clearBtn}
        {noteToggle}
        <TimerBar tracker={tracker} note={noteVal || undefined} onLogged={clearNote} />
      </>
    )
  }

  // value (default)
  const goal = v.goal
  const isSum = goal?.type === 'reach' && goal?.aggregation === 'sum'
  const presets = v.presets || []
  const submit = async () => {
    if (numInput === '') return
    const n = Number(numInput)
    if (Number.isNaN(n)) return
    const res = await logNumber(tracker, toStored(n, scale), { op: isSum ? 'add' : 'set', note: noteVal || undefined })
    if (res?.ok !== false) {
      setNumInput('')
      clearNote()
    }
  }
  const logPreset = async (p) => {
    const res = await applyPreset(tracker, p, noteVal || undefined)
    if (res?.ok !== false) clearNote()
  }
  const presetBar = presets.length > 0 && (
    <div className="preset-bar" key="presetbar">
      {presets.map((p) => (
        <button key={p.id || presetLabel(p, scale, v.unit)} className="chip preset-chip" onClick={() => logPreset(p)}>
          {presetLabel(p, scale, v.unit)}
        </button>
      ))}
    </div>
  )
  return (
    <>
      {noteBar}
      {presetBar}
      {clearBtn}
      {noteToggle}
      <input
        className="log-input tnum grow"
        type="number"
        inputMode="decimal"
        placeholder={isSum ? 'add amount' : "today's value"}
        value={numInput}
        onChange={(e) => setNumInput(e.target.value)}
        onKeyDown={(e) => e.key === 'Enter' && submit()}
      />
      <button className="btn btn-primary btn-lg" onClick={submit} disabled={numInput === ''}>
        {isSum ? 'Add' : 'Log'}
      </button>
    </>
  )
}
