import { useState, useEffect, useRef } from 'react'
import { inputMethodOf } from '../constants/kinds.js'
import { toStored, fromStored } from '../utils/scale.js'
import { logNumber, applyPreset, clearDay, tapToggle } from '../state/trackerStore.js'
import { todayValueScaled, todayState, habitPeriod, habitTarget, allTimeMaxScaled } from '../utils/metrics.js'
import { fmtShort } from '../utils/soloView.js'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import CounterBar from './CounterBar.jsx'
import RatingBar from './RatingBar.jsx'

const round3 = (n) => Math.round(n * 1000) / 1000

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  const num = fmtShort(fromStored(p.value || 0, scale), scale)
  return `${p.op === 'add' ? '+' : ''}${num}${unit ? ` ${unit}` : ''}`
}

/**
 * The number track's foot — MULTITRACK §G (the solo's foot), §D (the
 * mechanics). One mechanic per input method, the row IS the control:
 *
 *   toggle  → yes / no WORDS (tapToggle for yes, a recorded 0 for no)
 *   counter → TAPPER (serialized ± through stepCounter)
 *   rating  → the rating WORDS (or a Scrub past ten steps)
 *   value   → SCRUB — drag the row, the goal is a notch, typing keeps the
 *             exact figure the user meant
 *
 * It also owns the two quiet words every method shares: `Note` (an optional
 * line carried onto the entry) and `Clear today`. Number-only; the host gates
 * on !connected && !archived before mounting it.
 */
export default function NumberEntryBar({ tracker, entries }) {
  const method = inputMethodOf(tracker) || 'value'
  const [note, setNote] = useState('')
  const [noteOpen, setNoteOpen] = useState(false)
  // The scrub ceiling grows when a typed value goes past it, so the row can
  // always represent what the user actually entered.
  const [ceiling, setCeiling] = useState(0)
  // A typed commit's EXACT scaled value, captured in parse() before Scrub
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

  const noteLine = noteOpen ? (
    <div className="mt-jot">
      <span className="mt-jot-gut">note</span>
      <input
        className="mt-jot-in"
        placeholder="What happened?"
        value={note}
        onChange={(e) => setNote(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Escape') setNoteOpen(false)
        }}
        maxLength={1000}
        aria-label="Note for this entry"
        autoFocus
      />
    </div>
  ) : null

  const words = (
    <>
      <Btn
        variant="text"
        size="s"
        onClick={() => setNoteOpen((o) => !o)}
        aria-pressed={noteOpen || !!noteVal}
        ariaLabel={noteOpen ? 'Hide the note' : 'Add a note'}
      >
        Note
      </Btn>
      {loggedToday ? (
        <Btn variant="text" size="s" onClick={() => clearDay(tracker)}>
          Clear today
        </Btn>
      ) : null}
    </>
  )

  if (method === 'toggle') {
    const period = habitPeriod(tracker)
    const target = habitTarget(tracker)
    const state = todayState(entries, period, target)
    const today = todayValueScaled(entries)
    const value = today === undefined ? null : state === 'hit' || today >= 1 ? 'yes' : 'no'
    const pick = async (id) => {
      const res =
        id === 'yes'
          ? await tapToggle(tracker, entries, { note: noteVal || undefined })
          : await logNumber(tracker, 0, { note: noteVal || undefined })
      if (res?.ok !== false) clearNote()
    }
    return (
      <div className="mt-solo-foot">
        {noteLine}
        <div className="mt-solo-foot-row">
          <Words
            className="mt-grow"
            value={value}
            onChange={pick}
            ariaLabel={`${v.name || 'Today'} — kept today?`}
            options={[
              { id: 'yes', label: 'Yes' },
              { id: 'no', label: 'No' },
            ]}
          />
          {words}
        </div>
      </div>
    )
  }

  if (method === 'counter') {
    return (
      <div className="mt-solo-foot">
        {noteLine}
        <div className="mt-solo-foot-row">{words}</div>
        <CounterBar tracker={tracker} entries={entries} note={noteVal || undefined} onLogged={clearNote} />
      </div>
    )
  }

  if (method === 'rating') {
    return (
      <div className="mt-solo-foot">
        {noteLine}
        <div className="mt-solo-foot-row">{words}</div>
        <RatingBar tracker={tracker} entries={entries} note={noteVal || undefined} onLogged={clearNote} />
      </div>
    )
  }

  // value — SCRUB
  const goal = v.goal
  const isSum = goal?.type === 'reach' && goal?.aggregation === 'sum'
  const presets = v.presets || []
  const todayScaled = todayValueScaled(entries) || 0
  const targetScaled = Number.isFinite(goal?.targetValue) ? goal.targetValue : null

  // The row has to span something: the goal, the best day so far, today, or a
  // sane starting range — whichever is largest, with headroom.
  const unitStep = toStored(1, scale) || 1
  const base = Math.max(targetScaled || 0, allTimeMaxScaled(entries) || 0, todayScaled, unitStep * 10)
  const maxScaled = Math.max(unitStep, Math.round(base * 1.5), ceiling)
  // ~100 steps across the row, so a drag is usable and haptics don't machine-gun.
  const step = Math.max(1, Math.round(maxScaled / 100))

  const format = (x) => String(round3(fromStored(x, scale)))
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
    // A sum goal accumulates: write the DELTA through the op:'add' path, so
    // the day's running total climbs rather than resets.
    const res = isSum
      ? await logNumber(tracker, value - todayScaled, { op: 'add', note: noteVal || undefined })
      : await logNumber(tracker, value, { op: 'set', note: noteVal || undefined })
    if (res?.ok !== false) clearNote()
  }

  const logPreset = async (p) => {
    const res = await applyPreset(tracker, p, noteVal || undefined)
    if (res?.ok !== false) clearNote()
  }

  // An unlogged day speaks its VERB in the figure itself: a bold "0" would
  // claim a reading that was never taken (§G). The Scrub prints the
  // placeholder until the row is touched, and the hint says the range.
  const unlogged = todayValueScaled(entries) == null
  const targetHint =
    targetScaled != null ? `target ${fmtShort(fromStored(targetScaled, scale), scale)}${v.unit ? ` ${v.unit}` : ''}` : 'drag or type'
  const hint = unlogged ? targetHint : isSum ? 'running total today' : 'today'

  return (
    <div className="mt-solo-foot">
      {noteLine}
      <div className="mt-solo-foot-row">
        {presets.map((p) => (
          <Btn
            key={p.id || presetLabel(p, scale, v.unit)}
            variant="line"
            size="s"
            onClick={() => logPreset(p)}
            ariaLabel={`Log ${presetLabel(p, scale, v.unit)}`}
          >
            {presetLabel(p, scale, v.unit)}
          </Btn>
        ))}
        {words}
      </div>
      <Scrub
        value={todayScaled}
        min={0}
        max={maxScaled}
        step={step}
        target={targetScaled}
        unit={v.unit}
        tape={tracker}
        fine
        format={format}
        parse={parse}
        onCommit={commit}
        hint={hint}
        placeholder={unlogged ? 'Drag to log' : undefined}
        ariaLabel={`${v.name || 'Today'} — today's figure${v.unit ? ` in ${v.unit}` : ''}`}
      />
    </div>
  )
}
