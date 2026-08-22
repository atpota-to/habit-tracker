import { useState, useEffect, useRef } from 'react'
import { inputMethodOf } from '../constants/kinds.js'
import { toStored, fromStored, formatStored } from '../utils/scale.js'
import { formatReading } from '../utils/format.js'
import { logNumber, applyPreset, clearDay, tapToggle } from '../state/trackerStore.js'
import {
  todayValueScaled,
  todayState,
  habitPeriod,
  habitTarget,
  allTimeMaxScaled,
} from '../utils/metrics.js'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Toggle from './grain/Toggle.jsx'
import ScrubRow from './grain/ScrubRow.jsx'
import { Group } from './grain/Row.jsx'
import CounterBar from './CounterBar.jsx'
import RatingBar from './RatingBar.jsx'

const round3 = (n) => Math.round(n * 1000) / 1000

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  const num = formatStored(p.value || 0, scale)
  return `${p.op === 'add' ? '+' : ''}${num}${unit ? ` ${unit}` : ''}`
}

// Entry control for the Number substrate. Dispatches by input method:
//   toggle  → a Toggle ROW (the row is the switch) + a Missed chip
//   counter → CounterBar (TAP TEMPO, serialized ± through stepCounter)
//   rating  → RatingBar (the COMB)
//   value   → ScrubRow (this component) — drag the row itself, the target is a
//             notch, the typed fallback keeps arbitrary precision
// Owns the shared optional-note field used by every method (a margin jot) and
// the quick-log preset chips. Number-only; the parent gates on
// !connection && !archived before rendering.
export default function NumberEntryBar({ tracker, entries }) {
  const method = inputMethodOf(tracker) || 'value'
  const [note, setNote] = useState('')
  const [noteOpen, setNoteOpen] = useState(false)
  // The scrub ceiling grows when a typed value goes past it, so the row can
  // always represent what the user actually entered.
  const [ceiling, setCeiling] = useState(0)
  // A typed commit's EXACT scaled value, captured in parse() before ScrubRow
  // snaps it to the row's step/max — so typing is never quantised or clamped.
  const typedRef = useRef(null)

  useEffect(() => {
    setNote('')
    setNoteOpen(false)
    setCeiling(0)
    typedRef.current = null
  }, [tracker.uri])

  const v = tracker.value || {}
  const scale = v.scale || 0
  const noteVal = note.trim()
  const clearNote = () => {
    setNote('')
    setNoteOpen(false)
  }
  const loggedToday = todayValueScaled(entries) !== undefined

  const noteRow = noteOpen ? (
    <div className="g-jot" key="notebar">
      <div className="g-jot-gut">
        <span>note</span>
      </div>
      <input
        className="g-jot-in"
        placeholder="Add a note (optional)"
        value={note}
        onChange={(e) => setNote(e.target.value)}
        onKeyDown={(e) => e.key === 'Escape' && setNoteOpen(false)}
        maxLength={1000}
        aria-label="Note"
        autoFocus
      />
    </div>
  ) : null

  const noteChip = (
    <Chip
      key="notetoggle"
      ghost
      // A written-but-collapsed note used to be flagged with an ad-hoc "•"
      // glued to the word. The chip's own pressed state is the mark Grain has.
      selected={noteOpen || !!noteVal}
      onClick={() => setNoteOpen((o) => !o)}
      ariaLabel={noteOpen ? 'Hide note' : 'Add a note'}
    >
      Note
    </Chip>
  )
  // "Clear" alone sat a tap away from the detail body's own "Clear this day",
  // which acts on whichever day the strata is parked on. Name the day it clears.
  const clearChip = loggedToday ? (
    <Chip key="clear" ghost onClick={() => clearDay(tracker)}>
      Clear today
    </Chip>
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
        {noteRow}
        <ChipStrip>
          {noteChip}
          <Chip key="missed" ghost onClick={logMissed}>
            Missed
          </Chip>
          {clearChip}
        </ChipStrip>
        <Group>
          <Toggle
            label={v.name || 'Today'}
            checked={hit}
            onChange={done}
            onLabel="Done"
            offLabel="Not yet"
          />
        </Group>
      </>
    )
  }

  if (method === 'counter') {
    return (
      <>
        {noteRow}
        <ChipStrip>
          {noteChip}
          {clearChip}
        </ChipStrip>
        <Group>
          <CounterBar tracker={tracker} entries={entries} note={noteVal || undefined} onLogged={clearNote} />
        </Group>
      </>
    )
  }

  if (method === 'rating') {
    return (
      <>
        {noteRow}
        <ChipStrip>
          {noteChip}
          {clearChip}
        </ChipStrip>
        <RatingBar tracker={tracker} entries={entries} note={noteVal || undefined} onLogged={clearNote} />
      </>
    )
  }

  // value (default) — SCRUB
  const goal = v.goal
  const isSum = goal?.type === 'reach' && goal?.aggregation === 'sum'
  const presets = v.presets || []
  const todayScaled = todayValueScaled(entries) || 0
  const targetScaled = Number.isFinite(goal?.targetValue) ? goal.targetValue : null

  // The row has to span something: the goal, the best day so far, today, or a
  // sane starting range — whichever is largest, with headroom.
  const unitStep = toStored(1, scale) || 1
  const base = Math.max(
    targetScaled || 0,
    allTimeMaxScaled(entries) || 0,
    todayScaled,
    unitStep * 10,
  )
  const maxScaled = Math.max(unitStep, Math.round(base * 1.5), ceiling)
  // ~100 steps across the row, so a drag is usable and haptics don't machine-gun.
  const step = Math.max(1, Math.round(maxScaled / 100))

  const format = (x) => formatReading(round3(fromStored(x, scale)), v.unit)
  const parse = (s) => {
    const n = Number(String(s).replace(/[^0-9.eE+-]/g, ''))
    if (!Number.isFinite(n)) {
      typedRef.current = null
      return null
    }
    const stored = toStored(n, scale)
    typedRef.current = stored
    return stored
  }

  const commit = async (next) => {
    // A typed value wins over the snapped/clamped one the row hands back.
    const exact = typedRef.current
    typedRef.current = null
    const value = exact != null ? exact : next
    if (value > maxScaled) setCeiling(Math.round(value * 1.25))
    // A sum goal accumulates: write the DELTA through the same op:'add' path the
    // old "Add" field used, so the day's running total climbs rather than resets.
    const res = isSum
      ? await logNumber(tracker, value - todayScaled, { op: 'add', note: noteVal || undefined })
      : await logNumber(tracker, value, { op: 'set', note: noteVal || undefined })
    if (res?.ok !== false) clearNote()
  }

  const logPreset = async (p) => {
    const res = await applyPreset(tracker, p, noteVal || undefined)
    if (res?.ok !== false) clearNote()
  }

  return (
    <>
      {noteRow}
      <ChipStrip>
        {presets.map((p) => (
          <Chip key={p.id || presetLabel(p, scale, v.unit)} onClick={() => logPreset(p)}>
            {presetLabel(p, scale, v.unit)}
          </Chip>
        ))}
        {noteChip}
        {clearChip}
      </ChipStrip>
      <ScrubRow
        label={v.name || (isSum ? 'Add amount' : 'Today')}
        sub={isSum ? 'running total' : 'today'}
        value={todayScaled}
        min={0}
        max={maxScaled}
        step={step}
        target={targetScaled}
        unit={v.unit}
        fine
        // An unlogged day speaks its verb, same as the home board and Quick
        // Log — a bold "0 ml" claims a reading that was never taken.
        placeholder={todayValueScaled(entries) == null ? 'Drag to log' : null}
        format={format}
        parse={parse}
        onCommit={commit}
        ariaLabel={v.name || 'Value'}
      />
    </>
  )
}
