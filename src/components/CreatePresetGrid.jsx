import { useEffect, useRef, useState } from 'react'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import { useScrub } from './grain/useScrub.js'
import { HAPTIC, HOLD_MS, TAP_GAP_DIVISOR, TAP_GAP_MAX, TAP_GAP_MIN } from './grain/constants.js'
import SubstrateIcon from './SubstrateIcon.jsx'
import { PRESET_CATALOG } from '../constants/kinds.js'
import { haptic } from '../utils/haptics.js'
import { clamp, cx, formatClockMs, pctStr } from '../utils/grain.js'

// STEP 2 — PICK THE GESTURE, NOT THE TYPE.
//
// Six rows, each carrying a live, touchable miniature of the mechanic you would
// actually use every day. You choose by feel, not by reading a type noun: drag a
// value, comb a rating, tap a count, hold a clock, write a line, fill a form.
// Every choice resolves to a real (substrate, inputMethod) pair from
// constants/kinds.js — the same preset objects PRESET_CATALOG carries, so
// `onPick(preset)` is unchanged for every caller.
//
// The remaining catalog shapes (yes/no, choice, journal, scorecard, project)
// follow underneath as plain rows: nothing is hidden, nothing is gated.

const byId = (id) => PRESET_CATALOG.find((p) => p.id === id)

// list:note has no catalog tile (the catalog ships the composer flavour), but it
// IS the margin-jot mechanic, so the gesture row builds the preset itself.
const NOTE_PRESET = {
  id: 'note',
  label: 'Note',
  blurb: 'Quick lines',
  icon: 'PenLine',
  substrate: 'list',
  inputMethod: 'note',
  defaults: {},
}

const GESTURES = [
  { mech: 'scrub', title: 'Drag along', sub: 'a measurement you slide to', preset: byId('measurement') },
  { mech: 'comb', title: 'Comb across', sub: 'a rating, 1 to 10', preset: byId('rating') },
  { mech: 'tap', title: 'Tap to count', sub: 'one tap per thing', preset: byId('counter') },
  { mech: 'band', title: 'Hold to run', sub: 'a clock you start and stop', preset: byId('stopwatch') },
  { mech: 'jot', title: 'Write a line', sub: 'a line of text, timestamped', preset: NOTE_PRESET },
  { mech: 'form', title: 'Fill a form', sub: 'a row of columns', preset: byId('multifield') },
].filter((g) => g.preset)

const GESTURE_IDS = GESTURES.map((g) => g.preset.id)
const OTHERS = PRESET_CATALOG.filter((p) => !GESTURE_IDS.includes(p.id))

const JOT_WORDS = ['sowed', 'the', 'broad', 'beans']
// Two named cells, because three grey rules read as a loading skeleton, not a form.
const FORM_CELLS = [
  { label: 'reps', value: '12' },
  { label: 'kg', value: '40' },
]
const DEMO_NOMINAL_MS = 60000

// The lede only promises what the first group actually does; the rows under the
// second head are picked by name, not tried. `lede` / `moreLabel` let the
// challenge wizard say the same thing in its own words.
const DEFAULT_LEDE = 'The six rows here are live — drag one, tap one, hold one. Whichever feels right is how you’ll log it.'
const DEFAULT_MORE_LABEL = 'More ways to log'

export default function CreatePresetGrid({ onPick, selectedId = null, lede = DEFAULT_LEDE, moreLabel = DEFAULT_MORE_LABEL }) {
  return (
    <>
      <p className="g-lede g-mt-5">{lede}</p>

      <div className="g-group g-mt-4" role="radiogroup" aria-label="How you will log it">
        {GESTURES.map((g) => (
          <GestureRow key={g.mech} gesture={g} selected={selectedId === g.preset.id} onSelect={() => onPick(g.preset)} />
        ))}
      </div>

      <Section label={moreLabel}>
        {/* These select in place exactly like the gesture radios above — no
            chevron, because the row keeps no navigation promise. */}
        <Group role="radiogroup" aria-label={moreLabel}>
          {OTHERS.map((p) => (
            <Row
              key={p.id}
              icon={<SubstrateIcon name={p.icon} size={16} />}
              label={p.label}
              sub={p.blurb}
              on={selectedId === p.id}
              onPress={() => onPick(p)}
              role="radio"
              aria-checked={selectedId === p.id}
            />
          ))}
        </Group>
      </Section>
    </>
  )
}

// One gesture row: the label on the left, the live mechanic on the right (or
// across the whole row, where the mechanic IS the row). Any interaction picks it.
function GestureRow({ gesture, selected, onSelect }) {
  const common = { title: gesture.title, sub: gesture.sub, selected, onSelect }
  if (gesture.mech === 'scrub') return <ScrubMini {...common} />
  if (gesture.mech === 'comb') return <CombMini {...common} />
  if (gesture.mech === 'tap') return <TapMini {...common} />
  if (gesture.mech === 'band') return <BandMini {...common} />
  if (gesture.mech === 'jot') return <JotMini {...common} />
  return <FormMini {...common} />
}

// Shared shell: a 2u radio row. `pre` renders before `.g-row` (the fill / pulse
// layers, which must be siblings of the content, not inside it).
function MiniRow({ title, sub, selected, onSelect, value, valueLive, valueQuiet, className, pre, right, bind, onKeyExtra, ...rest }) {
  const onKeyDown = (e) => {
    if (e.key === 'Enter' || e.key === ' ') {
      e.preventDefault()
      onSelect()
      return
    }
    if (onKeyExtra) onKeyExtra(e)
  }
  return (
    <div
      {...bind}
      className={cx('g-u2', 'g-u--press', selected && 'g-u--on', className)}
      role="radio"
      aria-checked={selected}
      tabIndex={0}
      onClick={onSelect}
      onKeyDown={onKeyDown}
      {...rest}
    >
      {pre}
      <div className={cx('g-row', right && 'g-row--pe')}>
        <span className="g-k g-k--stack g-trunc">
          <b>{title}</b>
          <span className="g-sub">{sub}</span>
        </span>
        {right}
        {value != null && <span className={cx('g-v', valueLive && 'g-v--ac', valueQuiet && 'g-v--q')}>{value}</span>}
      </div>
    </div>
  )
}

// SCRUB — the row is the control: drag anywhere along it.
function ScrubMini({ title, sub, selected, onSelect }) {
  const [v, setV] = useState(40)
  const scrub = useScrub({
    min: 0,
    max: 100,
    step: 5,
    value: v,
    onChange: setV,
    onCommit: (next) => {
      setV(next)
      onSelect()
    },
  })
  return (
    <MiniRow
      title={title}
      sub={sub}
      selected={selected}
      onSelect={onSelect}
      className="g-scrub"
      bind={{ ref: scrub.bind.ref, onPointerDown: scrub.bind.onPointerDown }}
      onKeyExtra={scrub.bind.onKeyDown}
      pre={
        // No end notch: `--ac` is for a target, and this demo has no target —
        // the bar only collided with the value sitting against the right edge.
        <span className={cx('g-fill', scrub.dragging && 'g-fill--live')} style={{ width: pctStr(v, 0, 100) }} aria-hidden="true" />
      }
      value={`${v} km`}
      valueLive={scrub.dragging}
    />
  )
}

// COMB — teeth the width of the cell; run a thumb across them.
function CombMini({ title, sub, selected, onSelect }) {
  const [v, setV] = useState(0)
  const scrub = useScrub({
    min: 1,
    max: 10,
    step: 1,
    value: v || 1,
    onChange: setV,
    onCommit: (next) => {
      setV(next)
      onSelect()
    },
    zones: true,
    immediate: true,
    bigStep: 1,
  })
  return (
    <MiniRow
      title={title}
      sub={sub}
      selected={selected}
      onSelect={onSelect}
      onKeyExtra={scrub.bind.onKeyDown}
      right={
        <span
          ref={scrub.bind.ref}
          onPointerDown={scrub.bind.onPointerDown}
          className="g-combwrap"
          style={{ width: 'calc(var(--u) * 4)', flex: 'none' }}
          aria-hidden="true"
        >
          <span className="g-comb">
            {Array.from({ length: 10 }, (_, i) => {
              const n = i + 1
              const state = v === 0 ? '' : n < v ? 'up' : n === v ? 'on' : ''
              return <i key={n} className={state || undefined} />
            })}
          </span>
        </span>
      }
      value={v > 0 ? String(v) : null /* silence until a reading — the title speaks the verb */}
      valueLive={scrub.dragging}
    />
  )
}

// TAP TEMPO — one tap per rep; the gaps are kept and drawn as the dot strip.
function TapMini({ title, sub, selected, onSelect }) {
  const [taps, setTaps] = useState([])
  const [ping, setPing] = useState(0)
  const last = useRef(0)
  const timer = useRef(null)

  useEffect(() => () => clearTimeout(timer.current), [])

  const tap = () => {
    const now = Date.now()
    const gap = last.current ? now - last.current : 0
    last.current = now
    haptic(HAPTIC.tap)
    setTaps((t) => [...t, gap].slice(-8))
    setPing((p) => p + 1)
    clearTimeout(timer.current)
    // Settle: a pause ends the burst, exactly like the real counter.
    timer.current = setTimeout(() => {
      last.current = 0
      setTaps([])
    }, 2400)
    onSelect()
  }

  return (
    <MiniRow
      title={title}
      sub={sub}
      selected={selected}
      onSelect={tap}
      className="g-tapper"
      pre={<span key={ping} className={cx('g-pulse', ping > 0 && 'g-pulse--go')} aria-hidden="true" />}
      right={
        <span className="g-taps" style={{ width: 'calc(var(--u) * 3)', flex: 'none' }} aria-hidden="true">
          {taps.map((gap, i) => (
            <i key={i} style={{ marginLeft: i === 0 ? 0 : clamp(gap / TAP_GAP_DIVISOR, TAP_GAP_MIN, TAP_GAP_MAX) }} />
          ))}
        </span>
      }
      value={taps.length ? String(taps.length) : null /* a bare 0 would claim a reading */}
      valueLive={taps.length > 0}
    />
  )
}

// RUNNING BAND — press and hold to start, tap to stop. The fill is the clock.
function BandMini({ title, sub, selected, onSelect }) {
  const [startedAt, setStartedAt] = useState(null)
  const [now, setNow] = useState(0)
  const hold = useRef(null)
  // True for the pointer sequence whose hold matured — so the release that
  // follows a successful start does not immediately stop the clock again.
  const armed = useRef(false)

  useEffect(() => {
    if (!startedAt) return undefined
    const id = setInterval(() => setNow(Date.now()), 250)
    return () => clearInterval(id)
  }, [startedAt])
  useEffect(() => () => clearTimeout(hold.current), [])

  const elapsed = startedAt ? Math.max(0, now - startedAt) : 0

  const onPointerDown = () => {
    armed.current = false
    if (startedAt) return
    hold.current = setTimeout(() => {
      hold.current = null
      armed.current = true
      haptic(HAPTIC.clockStart)
      setStartedAt(Date.now())
      setNow(Date.now())
    }, HOLD_MS)
  }
  const onPointerUp = () => {
    clearTimeout(hold.current)
    hold.current = null
    if (armed.current) {
      armed.current = false
      return
    }
    // A tap (no hold) stops a running clock — the real mechanic exactly.
    if (startedAt) {
      haptic(HAPTIC.clockStop)
      setStartedAt(null)
    }
  }

  return (
    <MiniRow
      title={title}
      sub={sub}
      selected={selected}
      onSelect={onSelect}
      className={cx('g-band', startedAt && 'g-band--live')}
      bind={{ onPointerDown, onPointerUp, onPointerCancel: onPointerUp }}
      pre={
        <span
          className={cx('g-fill', startedAt && 'g-fill--live')}
          style={{ width: pctStr(elapsed % DEMO_NOMINAL_MS, 0, DEMO_NOMINAL_MS) }}
          aria-hidden="true"
        />
      }
      value={startedAt ? formatClockMs(elapsed) : 'hold'}
      valueLive={!!startedAt}
      valueQuiet={!startedAt /* idle "hold" is an instruction, not a measurement */}
    />
  )
}

// MARGIN JOT — the timestamp gutter, then the words. Tap to write the next one.
// (The caret this used to draw — a 1px hairline stood on end — floated above the
// text as a stray dot; the stamp is the mechanic's real signature anyway.)
function JotMini({ title, sub, selected, onSelect }) {
  const [n, setN] = useState(0)
  const write = () => {
    haptic(HAPTIC.jot)
    setN((k) => (k >= JOT_WORDS.length ? 0 : k + 1))
    onSelect()
  }
  const text = JOT_WORDS.slice(0, n).join(' ')
  return (
    <MiniRow
      title={title}
      sub={sub}
      selected={selected}
      onSelect={write}
      right={
        <span
          className="g-inline"
          style={{ flex: 'none', gap: 'var(--sp-3)' }}
          aria-hidden="true"
        >
          <span className="g-label">9:41</span>
          <span className={cx('g-v', 'g-trunc', !text && 'g-v--q')}>{text || 'jot a line…'}</span>
        </span>
      }
    />
  )
}

// FORM — named cells you fill in, one column at a time.
function FormMini({ title, sub, selected, onSelect }) {
  const [filled, setFilled] = useState(0)
  const fill = () => {
    haptic(HAPTIC.pick)
    setFilled((f) => (f >= FORM_CELLS.length ? 0 : f + 1))
    onSelect()
  }
  return (
    <MiniRow
      title={title}
      sub={sub}
      selected={selected}
      onSelect={fill}
      right={
        <span
          className="g-inline"
          style={{ flex: 'none', gap: 'var(--sp-4)' }}
          aria-hidden="true"
        >
          {FORM_CELLS.map((c, i) => (
            <span key={c.label} className="g-inline" style={{ gap: 'var(--sp-2)' }}>
              <span className="g-label">{c.label}</span>
              <span className={cx('g-v', i >= filled && 'g-v--q')}>{c.value}</span>
            </span>
          ))}
        </span>
      }
    />
  )
}
