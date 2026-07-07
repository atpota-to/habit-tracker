import { useState, useEffect } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { Check, Plus, Minus, LayoutGrid, SlidersHorizontal, Folder, ChevronDown, PenLine, Table2, Square } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import { substrateStyle, substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'
import {
  useTrackers,
  logNumber,
  applyPreset,
  toggleMilestone,
  tapToggle,
  untapToggle,
  stepCounter,
  addListEntry,
  projectMilestoneStatus,
  trackerByUri,
} from '../state/trackerStore.js'
import { useClock, startClock, stopClock } from '../state/clockStore.js'
import { openCreate, openChallengeCreate, openDetail, openQuickLogEdit, openLogComposer, openFormComposer } from '../state/uiStore.js'
import { normalizeQuickLog, resolveLayout, resolveTap } from '../utils/quicklog.js'
import { todayLocalDate } from '../services/trackerService.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored, toStored, formatStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { formatClock, formatDuration } from '../utils/duration.js'
import { haptic } from '../utils/haptics.js'
import { todayValueScaled } from '../utils/metrics.js'
import { hasConnection } from '../utils/connection.js'
import { pushToast } from '../state/toastStore.js'
import { skyForChoice } from '../utils/sky.js'
import { getThemeChoice } from '../utils/theme.js'

const stop = (e) => e.stopPropagation()

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  return `${p.op === 'add' ? '+' : ''}${formatStored(p.value || 0, scale)}${unit ? ` ${unit}` : ''}`
}

// The next not-yet-complete milestone of a project, resolving linked-milestone
// completion (derived) so an auto-checked linked row isn't offered as "next".
function nextMilestone(tracker) {
  return projectMilestoneStatus(tracker).find((m) => !m.done && !m.broken) || null
}

// Whole seconds since an ISO start (the running clock's elapsed display).
const elapsedSeconds = (startedAt) => Math.max(0, Math.floor((Date.now() - Date.parse(startedAt)) / 1000))

// Re-render once a second while `active` — so a "recording <elapsed>" readout
// that's derived from Date.now() at render time actually ticks (the clock store
// holds no interval; each surface drives its own).
function useSecondTick(active) {
  const [, setTick] = useState(0)
  useEffect(() => {
    if (!active) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [active])
}

// Today's summed session seconds for a Time tracker (many entries per day).
function todayTimeSecs(entries) {
  const today = todayLocalDate()
  let s = 0
  for (const e of entries || []) {
    if (e.value?.date === today) s += Number(e.value?.value) || 0
  }
  return s
}

// Pinned "recording now" banner at the top of Quick Log — quick access to the
// active timer regardless of where its row sits (or if it's archived/filtered).
// Self-ticking so only the banner re-renders each second, not the whole sheet.
function RunningBanner({ running }) {
  useSecondTick(true)
  const tracker = trackerByUri(running.trackerUri)
  const secs = elapsedSeconds(running.startedAt)
  const stopNow = async () => {
    const logged = secs
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
  }
  return (
    <div className="ql-running">
      <button type="button" className="ql-running-main" onClick={() => openDetail(running.trackerUri)}>
        <span className="ql-running-dot" aria-hidden="true" />
        <span className="ql-running-name truncate">{tracker?.value?.name || 'Timer'}</span>
        <span className="ql-running-time tnum" aria-live="off">{formatClock(secs)}</span>
      </button>
      <button type="button" className="ql-running-stop" onClick={stopNow}>
        <Square size={14} strokeWidth={2.4} /> Stop
      </button>
    </div>
  )
}

// ---- per-substrate quick control (right side of a FULL row) ----

function ToggleQuick({ tracker, entries }) {
  const done = (todayValueScaled(entries) || 0) >= 1
  return (
    <button
      type="button"
      className={`ql-check${done ? ' done' : ''}`}
      onClick={() => (done ? untapToggle(tracker, entries) : tapToggle(tracker, entries))}
      aria-label={done ? 'Logged today, tap to clear' : 'Mark done today'}
    >
      <Check size={20} strokeWidth={2.8} />
    </button>
  )
}

function CounterQuick({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const step = Number(v.entry?.step) || 1
  const delta = toStored(step, scale)
  const todayS = todayValueScaled(entries) || 0
  return (
    <div className="ql-counter" onClick={stop}>
      <button
        type="button"
        className="ql-step"
        onClick={() => stepCounter(tracker, -delta)}
        disabled={todayS <= 0}
        aria-label="Decrease"
      >
        <Minus size={16} strokeWidth={2.8} />
      </button>
      <span className="ql-count tnum">{formatNum(fromStored(todayS, scale))}</span>
      <button type="button" className="ql-step" onClick={() => stepCounter(tracker, delta)} aria-label="Increase">
        <Plus size={16} strokeWidth={2.8} />
      </button>
    </div>
  )
}

function ValueQuick({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const goal = goalOf(tracker)
  const isSum = goal?.type === 'reach' && goal?.aggregation === 'sum'
  const [input, setInput] = useState('')
  const submit = async () => {
    if (input === '') return
    const n = Number(input)
    if (Number.isNaN(n)) return
    const res = await logNumber(tracker, toStored(n, scale), isSum ? { op: 'add' } : {})
    if (res?.ok !== false) setInput('') // keep the value if a guardrail blocked it
  }
  return (
    <div className="ql-num" onClick={stop}>
      <input
        className="log-input tnum"
        type="number"
        inputMode="decimal"
        placeholder={isSum ? '+ add' : 'value'}
        value={input}
        onChange={(e) => setInput(e.target.value)}
        onKeyDown={(e) => e.key === 'Enter' && submit()}
      />
      <button className="log-btn" onClick={submit} disabled={input === ''}>
        {isSum ? 'Add' : 'Log'}
      </button>
    </div>
  )
}

function ListQuick({ tracker }) {
  const [input, setInput] = useState('')
  const [busy, setBusy] = useState(false)
  // Guarded: list entries APPEND (fresh TID rkey each write), so a held Enter key
  // would create duplicates — unlike the idempotent Number upserts.
  const submit = async () => {
    if (!input.trim() || busy) return
    setBusy(true)
    try {
      const res = await addListEntry(tracker, { text: input })
      if (res?.ok) setInput('')
    } finally {
      setBusy(false)
    }
  }
  return (
    <div className="ql-num" onClick={stop}>
      <input
        className="log-input ql-write"
        type="text"
        placeholder="Write…"
        value={input}
        onChange={(e) => setInput(e.target.value)}
        onKeyDown={(e) => e.key === 'Enter' && submit()}
        maxLength={3000}
      />
      <button className="log-btn" onClick={submit} disabled={!input.trim()}>
        Add
      </button>
    </div>
  )
}

// Time control: the stopwatch in the row's control slot. Running HERE = a mono
// ticking elapsed (1s local interval — the store holds no interval) + Stop;
// idle = today's total + Start. When ANOTHER tracker's clock runs, Start simply
// switches — clockStore stops (and logs) the other session first — and a tiny
// caption says so. Reuses the counter's mono-reading classes.
function TimeQuick({ tracker, entries }) {
  const { running } = useClock()
  const mine = running?.trackerUri === tracker.uri
  const [, setTick] = useState(0)
  useEffect(() => {
    if (!mine) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [mine])

  if (mine) {
    const stopNow = async () => {
      const logged = elapsedSeconds(running.startedAt)
      const res = await stopClock()
      if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
    }
    return (
      <div className="ql-counter" onClick={stop}>
        <span className="ql-count tnum">{formatClock(elapsedSeconds(running.startedAt))}</span>
        <button className="log-btn" onClick={stopNow}>
          Stop
        </button>
      </div>
    )
  }

  const categories = tracker.value?.categories || []
  return (
    <div className="ql-counter" onClick={stop}>
      <span className="ql-count tnum">{formatDuration(todayTimeSecs(entries))}</span>
      {running && (
        <span className="tiny muted" title="Stops the other tracker’s clock and logs it">
          switches
        </span>
      )}
      <button className="log-btn" onClick={() => startClock(tracker, { category: categories[0] || null })}>
        Start
      </button>
    </div>
  )
}

// Category chips under a Time row — one tap starts the clock in that bucket
// (the Time twin of the Number preset chips). Hidden while THIS tracker's clock
// runs; if another tracker's clock runs, starting here switches (clockStore
// stops + logs the other session first).
function TimeCategoryChips({ tracker }) {
  const { running } = useClock()
  const categories = tracker.value?.categories || []
  if (!categories.length || running?.trackerUri === tracker.uri) return null
  return (
    <div className="ql-presets" onClick={stop}>
      {categories.map((c) => (
        <button key={c} className="chip preset-chip" onClick={() => startClock(tracker, { category: c })}>
          {c}
        </button>
      ))}
    </div>
  )
}

function OpenComposerQuick({ onOpen, label, icon }) {
  return (
    <button type="button" className="ql-open" onClick={onOpen}>
      {icon} {label}
    </button>
  )
}

function ProjectQuick({ tracker }) {
  const next = nextMilestone(tracker)
  if (!next) return <span className="tiny muted">Done ✓</span>
  return (
    <button
      type="button"
      className="ql-check"
      onClick={() => toggleMilestone(tracker, next.id)}
      aria-label={`Complete milestone: ${next.title}`}
      title={next.title}
    >
      <Check size={18} strokeWidth={2.8} />
    </button>
  )
}

function FullControl({ tracker, entries }) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  if (substrate === 'time') return <TimeQuick tracker={tracker} entries={entries} />
  if (substrate === 'project') return <ProjectQuick tracker={tracker} />
  if (substrate === 'dataset') {
    return <OpenComposerQuick onOpen={() => openFormComposer(tracker.uri)} label="Add row" icon={<Table2 size={15} />} />
  }
  if (substrate === 'list') {
    // note/composer get an inline write box; choice opens the composer to pick.
    if (input === 'choice') {
      return <OpenComposerQuick onOpen={() => openLogComposer(tracker.uri)} label="Log" icon={<PenLine size={15} />} />
    }
    return <ListQuick tracker={tracker} />
  }
  // number
  if (input === 'toggle') return <ToggleQuick tracker={tracker} entries={entries} />
  if (input === 'counter') return <CounterQuick tracker={tracker} entries={entries} />
  return <ValueQuick tracker={tracker} entries={entries} />
}

// ---- open/kept partition (undone first, done sinks) ----

// Local civil day of an ISO timestamp — kept-today checks compare against
// todayLocalDate(), which is local, so a late-night UTC date must not leak.
function localDayOf(iso) {
  if (!iso) return null
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return null
  return todayLocalDate(d)
}

// Log-time label for the KEPT divider stratum; null when the entry carries no
// parseable timestamp (the row then shows just the ✓).
function timeLabel(iso) {
  if (!iso) return null
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return null
  return d.toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' })
}

// Classify a tracker for the sheet's strata: 'open' (nothing qualifying today),
// 'kept' (logged today, sinks below the divider), or 'hold' (neither — keeps
// its plain treatment in arranged order). The kept predicates mirror what the
// store/cards already use: number = a day-entry exists (todayValueScaled, so an
// explicit "missed" 0 still counts as logged — honest); list/dataset = any
// entry dated today; project = a manual milestone checked today (linked rows
// never persist doneAt), else open while a milestone remains. Connected
// trackers log themselves, so they are never "still open" and never claim a
// kept mark. Time is kept once a session landed today OR its clock is ticking
// right now (`running` from useClock). Returns { s, at? } where `at` is the
// log timestamp if known.
function classifyTracker(tracker, entries, running) {
  if (hasConnection(tracker)) return { s: 'hold' }
  const substrate = substrateOf(tracker)
  const today = todayLocalDate()
  if (substrate === 'project') {
    const doneToday = projectMilestoneStatus(tracker).filter((m) => m.done && !m.linked && localDayOf(m.doneAt) === today)
    if (doneToday.length) return { s: 'kept', at: doneToday.map((m) => m.doneAt).sort().pop() }
    return nextMilestone(tracker) ? { s: 'open' } : { s: 'hold' }
  }
  if (substrate === 'time') {
    const todays = (entries || []).filter((e) => e.value?.date === today)
    if (todays.length) return { s: 'kept', at: todays.map((e) => e.value?.createdAt).filter(Boolean).sort().pop() }
    return running?.trackerUri === tracker.uri ? { s: 'kept' } : { s: 'open' }
  }
  if (substrate === 'list' || substrate === 'dataset') {
    const todays = (entries || []).filter((e) => e.value?.date === today)
    if (!todays.length) return { s: 'open' }
    return { s: 'kept', at: todays.map((e) => e.value?.createdAt).filter(Boolean).sort().pop() }
  }
  // number
  const todayS = todayValueScaled(entries)
  if (todayS === undefined) return { s: 'open' }
  const e = (entries || []).find((x) => x.value?.date === today)
  // An explicit toggle "missed" (logged 0) still settles the day (it sinks
  // below the divider), but carries `miss` so the row wears an honest ×
  // instead of a success ✓ under the "Kept today" label.
  const miss = inputMethodOf(tracker) === 'toggle' && todayS === 0
  return { s: 'kept', miss, at: e?.value?.updatedAt || e?.value?.createdAt }
}

// ---- status subtitle ----

function statusText(tracker, entries, running) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    return `${rows.filter((m) => m.done).length}/${rows.length} milestones`
  }
  if (substrate === 'time') {
    // Durations always read through formatDuration — never raw second counts.
    if (running?.trackerUri === tracker.uri) return `recording ${formatDuration(elapsedSeconds(running.startedAt))}`
    const secs = todayTimeSecs(entries)
    return secs > 0 ? `${formatDuration(secs)} today` : 'not yet today'
  }
  if (substrate === 'list' || substrate === 'dataset') {
    const today = entries.filter((e) => e.value?.date === todayLocalDate()).length
    const word = substrate === 'dataset' ? (today === 1 ? 'row' : 'rows') : today === 1 ? 'entry' : 'entries'
    return today > 0 ? `${today} ${word} today` : 'Nothing logged today'
  }
  // number — prefer the goal status label when a goal exists.
  const status = deriveGoalStatus(tracker, entries)
  if (status.type !== 'none' && status.label) return status.label
  const scale = v.scale || 0
  if (inputMethodOf(tracker) === 'toggle') {
    return (todayValueScaled(entries) || 0) >= 1 ? 'Done today' : 'Not logged today'
  }
  const today = todayValueScaled(entries)
  return today != null ? `Today: ${formatNum(fromStored(today, scale))}${v.unit ? ` ${v.unit}` : ''}` : 'No value today'
}

function QuickRow({ tracker, entries, status }) {
  const { running } = useClock()
  useSecondTick(running?.trackerUri === tracker.uri) // tick the "recording …" subtitle
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const presets = substrate === 'number' && input !== 'toggle' ? tracker.value?.presets || [] : []
  const scale = tracker.value?.scale || 0
  const kept = status?.s === 'kept'
  const keptTime = kept ? timeLabel(status.at) : null
  return (
    <div className="ql-item" style={substrateStyle(substrate)}>
      <div
        className={`ql-row${status?.s === 'open' ? ' undone' : ''}`}
        onClick={() => openDetail(tracker.uri)}
        // Only when the row ITSELF is focused — keydown bubbling from the inline
        // inputs/buttons must not hijack typing (Space) or submits (Enter).
        onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openDetail(tracker.uri))}
        role="button"
        tabIndex={0}
      >
        <div className="ql-glyph">
          <TrackerGlyph icon={tracker.value?.icon} substrate={substrate} size={18} />
        </div>
        <div className="ql-main">
          <div className="ql-name truncate">{tracker.value?.name || 'Untitled'}</div>
          <div className="ql-sub">
            {kept && (
              <span className={status.miss ? 'ql-missed-mark' : 'ql-kept-mark'}>
                {status.miss ? '×' : '✓'}
                {keptTime ? ` ${keptTime}` : ''} ·{' '}
              </span>
            )}
            {statusText(tracker, entries, running)}
          </div>
        </div>
        <div className="ql-control">
          <FullControl tracker={tracker} entries={entries} />
        </div>
      </div>
      {presets.length > 0 && (
        <div className="ql-presets" onClick={stop}>
          {presets.map((p) => (
            <button key={p.id || presetLabel(p, scale, tracker.value?.unit)} className="chip preset-chip" onClick={() => applyPreset(tracker, p)}>
              {presetLabel(p, scale, tracker.value?.unit)}
            </button>
          ))}
        </div>
      )}
      {substrate === 'time' && <TimeCategoryChips tracker={tracker} />}
    </div>
  )
}

// ---- compact one-tap square button ----

function QuickSquare({ tracker, entries, item, status }) {
  const { running } = useClock()
  useSecondTick(running?.trackerUri === tracker.uri) // tick the "recording …" sub-label
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const [flash, setFlash] = useState(false)
  const tapVal = resolveTap(tracker, item)
  const preset = substrate === 'number' && input !== 'toggle' && tapVal ? (v.presets || []).find((p) => p.id === tapVal) : null
  // "Done" highlight only when a toggle's tap action is the (default) done toggle.
  const done = substrate === 'number' && input === 'toggle' && tapVal === 'done' && (todayValueScaled(entries) || 0) >= 1

  const tap = () => {
    if (substrate === 'number' && input === 'toggle') {
      if (tapVal === 'missed') logNumber(tracker, 0)
      else if (done) untapToggle(tracker, entries)
      else tapToggle(tracker, entries)
    } else if (substrate === 'number') {
      // counter/value/rating/timer — need a preset amount to log in one tap.
      if (!preset) return openDetail(tracker.uri)
      haptic('light')
      applyPreset(tracker, preset)
    } else if (substrate === 'time') {
      // One-tap stopwatch toggle: stop (and log) when OUR clock runs, else
      // start — clockStore auto-stops another tracker's clock first.
      haptic('light')
      if (running?.trackerUri === tracker.uri) stopClock()
      else startClock(tracker, { category: (v.categories || [])[0] || null })
    } else if (substrate === 'list') {
      return openLogComposer(tracker.uri)
    } else if (substrate === 'dataset') {
      return openFormComposer(tracker.uri)
    } else if (substrate === 'project') {
      const next = nextMilestone(tracker)
      if (!next) return
      toggleMilestone(tracker, next.id)
    }
    setFlash(true)
    setTimeout(() => setFlash(false), 420)
  }

  const sub =
    substrate === 'time'
      ? statusText(tracker, entries, running)
      : substrate === 'number' && input === 'toggle'
        ? tapVal === 'missed'
          ? 'Missed'
          : done
            ? 'Done ✓'
            : 'Tap'
        : substrate === 'number'
          ? preset
            ? presetLabel(preset, scale, v.unit)
            : 'Open'
          : substrate === 'list'
            ? 'Write'
            : substrate === 'dataset'
              ? 'Add row'
              : nextMilestone(tracker)
                ? 'Next'
                : 'Done ✓'

  return (
    <button
      type="button"
      className={`ql-square${done ? ' done' : ''}${flash ? ' flash' : ''}${status?.s === 'open' ? ' undone' : ''}`}
      style={substrateStyle(substrate)}
      onClick={tap}
      title={v.name || 'Untitled'}
    >
      {/* same undone/kept treatment the full rows get — squares (incl. inside
          folders) mustn't read as settled while the tracker is still open */}
      {status?.s === 'kept' && !done && (
        <span className={`ql-square-kept${status.miss ? ' miss' : ''}`} aria-hidden="true">
          {status.miss ? '×' : '✓'}
        </span>
      )}
      <span className="ql-square-glyph">
        <TrackerGlyph icon={v.icon} substrate={substrate} size={24} />
      </span>
      <span className="ql-square-name truncate">{v.name || 'Untitled'}</span>
      <span className="ql-square-sub truncate">{sub}</span>
      <AnimatePresence>
        {flash && (
          <motion.span
            className="ql-square-burst"
            initial={{ scale: 0.8, opacity: 0, filter: 'blur(3px)' }}
            animate={{ scale: 1, opacity: 1, filter: 'blur(0px)' }}
            exit={{ opacity: 0, filter: 'blur(2px)' }}
            transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
          >
            <Check size={26} strokeWidth={3} />
          </motion.span>
        )}
      </AnimatePresence>
    </button>
  )
}

// ---- collapsible folder of square buttons ----

function QuickFolder({ folder, byUri, entriesByTracker, statusByUri }) {
  const [open, setOpen] = useState(false)
  const children = (folder.items || []).map((c) => ({ item: c, tracker: byUri[c.uri] })).filter((x) => x.tracker)
  if (children.length === 0) return null
  // Folders hold their arranged slot, so the head surfaces how many of their
  // children still need the user — the closed folder mustn't hide open work.
  const openInside = children.filter(({ tracker }) => statusByUri?.[tracker.uri]?.s === 'open').length
  return (
    <div className={`ql-folder${open ? ' open' : ''}`}>
      <button type="button" className="ql-folder-head" onClick={() => setOpen((o) => !o)}>
        <span className="ql-folder-glyph">
          {folder.icon ? <span className="glyph-emoji" style={{ fontSize: 18 }}>{folder.icon}</span> : <Folder size={18} />}
        </span>
        <span className="ql-folder-name truncate">{folder.name}</span>
        {openInside > 0 && <span className="ql-folder-open tnum">{openInside} open</span>}
        <span className="tiny muted">{children.length}</span>
        <ChevronDown size={16} className="ql-folder-chev" />
      </button>
      {open && (
        <div className="ql-grid ql-folder-grid">
          {children.map(({ item, tracker }) => (
            <QuickSquare
              key={tracker.uri}
              tracker={tracker}
              entries={entriesByTracker[tracker.uri] || []}
              item={item}
              status={statusByUri?.[tracker.uri]}
            />
          ))}
        </div>
      )}
    </div>
  )
}

// Group a resolved layout into render blocks: runs of square items collapse into
// a single grid; full rows and folders are standalone blocks.
function toBlocks(layout) {
  const blocks = []
  let run = null
  for (const it of layout) {
    if (it.type === 'tracker' && it.size === 'square') {
      if (!run) {
        run = { type: 'grid', items: [] }
        blocks.push(run)
      }
      run.items.push(it)
    } else {
      run = null
      blocks.push({ type: it.type === 'folder' ? 'folder' : 'full', item: it })
    }
  }
  return blocks
}

export default function QuickLogSheet({ open, onClose }) {
  const { trackers, entriesByTracker, preferences } = useTrackers()
  const { running } = useClock() // re-partitions Time rows as the clock starts/stops
  // null = auto (expanded while KEPT ≤ 3); a tap pins an explicit choice.
  const [keptChoice, setKeptChoice] = useState(null)
  const active = trackers.filter((t) => !t.value?.archivedAt)
  const byUri = Object.fromEntries(active.map((t) => [t.uri, t]))
  const config = normalizeQuickLog(preferences?.value?.quickLog)
  const layout = resolveLayout(config, active)

  // Re-partition on every store change: a row logged while the sheet is open
  // sinks to the KEPT stratum on the next render. Folders stay put in arranged
  // order (their children may be mixed); connected/settled trackers hold their
  // arranged slot too, just without the still-open border.
  const statusByUri = {}
  for (const t of active) statusByUri[t.uri] = classifyTracker(t, entriesByTracker[t.uri] || [], running)
  const upperItems = []
  const keptItems = []
  for (const it of layout) {
    if (it.type === 'tracker' && statusByUri[it.uri]?.s === 'kept') keptItems.push(it)
    else upperItems.push(it)
  }
  // The count is a plain numeric claim, so it must see INSIDE folders too —
  // folders hold their slot in the strata, but their children still count.
  const openCount = layout
    .flatMap((it) => (it.type === 'folder' ? it.items || [] : [it]))
    .filter((c) => c.type === 'tracker' && statusByUri[c.uri]?.s === 'open').length
  const keptCollapsed = keptChoice ?? keptItems.length > 3

  // Dusk and night greet the evening pass; every other phase is a day sheet.
  const phase = skyForChoice(getThemeChoice()).phase
  const tonight = phase === 'dusk' || phase === 'night'

  const header = (
    <div className="ql-head">
      <h2>{tonight ? 'Tonight' : 'Today'}</h2>
      {active.length > 0 && (
        // Mono telemetry only — the count is a reading. (The old "each row
        // saves instantly" reassurance was a sentence wearing the instrument
        // voice; the honest Close button carries that meaning now.)
        <p className="ql-head-sub">{openCount} still open</p>
      )}
    </div>
  )

  // The bottom action dismisses — every row already saved itself. When a clock
  // is running, its banner rides directly above the Close button as a second
  // sticky bar, so Stop / open-timer stays one tap away instead of being buried
  // at the end of a long scroll (where the sticky footer covered it).
  const footer = (
    <>
      {running && <RunningBanner running={running} />}
      <button className="btn btn-primary btn-lg grow" onClick={onClose}>
        Close
      </button>
    </>
  )

  const renderBlocks = (items) =>
    toBlocks(items).map((b) => {
      if (b.type === 'grid') {
        return (
          <div key={`grid-${b.items[0]?.uri}`} className="ql-grid">
            {b.items.map((it) => (
              <QuickSquare key={it.uri} tracker={byUri[it.uri]} entries={entriesByTracker[it.uri] || []} item={it} />
            ))}
          </div>
        )
      }
      if (b.type === 'folder') {
        return <QuickFolder key={b.item.id} folder={b.item} byUri={byUri} entriesByTracker={entriesByTracker} />
      }
      const t = byUri[b.item.uri]
      return (
        // layout="position": a keyed row sliding between strata / closing gaps
        // animates its travel without stretching the glass panel.
        <motion.div key={t.uri} layout="position">
          <QuickRow tracker={t} entries={entriesByTracker[t.uri] || []} status={statusByUri[t.uri]} />
        </motion.div>
      )
    })

  // One flat keyed array so React keeps row identity as items cross the
  // divider (open → kept) and motion can animate the reshuffle.
  const children = renderBlocks(upperItems)
  if (keptItems.length > 0) {
    children.push(
      <button
        key="kept-divider"
        type="button"
        className={`ql-kept-divider${keptCollapsed ? ' collapsed' : ''}`}
        aria-expanded={!keptCollapsed}
        onClick={() => setKeptChoice(!keptCollapsed)}
      >
        <span>Kept today — {keptItems.length}</span>
        <span className="ql-kept-rule" aria-hidden="true" />
        <ChevronDown size={14} className="ql-kept-chev" aria-hidden="true" />
      </button>,
    )
    if (!keptCollapsed) children.push(...renderBlocks(keptItems))
  }

  return (
    <Sheet open={open} onClose={onClose} title="Quick log" header={header} footer={active.length ? footer : null}>
      {active.length === 0 ? (
        <div className="empty">
          <div className="empty-icon">
            <LayoutGrid size={24} />
          </div>
          <h3>No trackers yet</h3>
          <p className="muted" style={{ marginTop: 6, marginBottom: 16 }}>
            Create a tracker, then log to it in one tap from here.
          </p>
          <button className="btn btn-primary" onClick={openCreate}>
            <Plus size={16} /> New tracker
          </button>
        </div>
      ) : (
        <>
          <div className="ql-topbar">
            <div className="ql-topbar-actions">
              <button type="button" className="chip chip-ghost" onClick={openCreate}>
                <Plus size={14} /> Tracker
              </button>
              <button type="button" className="chip chip-ghost" onClick={() => openChallengeCreate()}>
                <Plus size={14} /> Challenge
              </button>
            </div>
            <button type="button" className="chip chip-ghost" onClick={openQuickLogEdit}>
              <SlidersHorizontal size={14} /> Customize
            </button>
          </div>
          <div className="ql-list">{children}</div>
        </>
      )}
    </Sheet>
  )
}
