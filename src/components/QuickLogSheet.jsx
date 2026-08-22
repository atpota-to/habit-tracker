import { useEffect, useRef, useState } from 'react'
import { ChevronRight, SlidersHorizontal } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import ScrubRow from './grain/ScrubRow.jsx'
import Comb from './grain/Comb.jsx'
import TapCounter from './grain/TapCounter.jsx'
import RunningBand from './grain/RunningBand.jsx'
import MarginJot from './grain/MarginJot.jsx'
import Toggle from './grain/Toggle.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { substrateOf, inputMethodOf } from '../constants/kinds.js'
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
import { formatReading } from '../utils/format.js'
import { formatClock, formatDuration } from '../utils/duration.js'
import { haptic } from '../utils/haptics.js'
import { todayValueScaled, allTimeMaxScaled } from '../utils/metrics.js'
import { hasConnection } from '../utils/connection.js'
import { pushToast } from '../state/toastStore.js'

// ---- small pure helpers -------------------------------------------------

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

// Evening greets the evening pass; every other hour is a day sheet. (The old
// sky-phase source is retired with the Observatory — the local clock is enough.)
function isTonight(d = new Date()) {
  const h = d.getHours()
  return h >= 18 || h < 5
}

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

// Scrub bounds for a Number tracker, all in SCALED integers. Explicit
// guardrails win (entry.min/max are the tracker's own hard bounds); otherwise
// the row spans a comfortable range around the goal target / the biggest value
// ever logged, so today's value always has somewhere to travel.
function numberBounds(tracker, entries) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const cfg = v.entry || {}
  const one = toStored(1, scale) || 1
  const status = deriveGoalStatus(tracker, entries)
  const target = Number.isFinite(status?.target) ? toStored(status.target, scale) : null
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  let max = Number.isFinite(cfg.max) ? cfg.max : null
  if (max == null) {
    const base = Math.max(target || 0, allTimeMaxScaled(entries) || 0, todayValueScaled(entries) || 0, one * 10)
    max = Math.ceil(base * 1.5)
  }
  if (max <= min) max = min + one
  const step = Number.isFinite(cfg.step) && cfg.step > 0 ? cfg.step : Math.max(1, Math.round((max - min) / 100))
  return { min, max, step, target, scale }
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

// Log-time label for a KEPT row; null when the entry carries no parseable
// timestamp (the row then shows just the mark).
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
// trackers log themselves, so they are never "still open", never claim a kept
// mark, and are never given a mechanic row. Time is kept once a session landed
// today OR its clock is ticking right now (`running` from useClock). Returns
// { s, at? } where `at` is the log timestamp if known.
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
  // instead of a ✓ under the "Kept today" label.
  const miss = inputMethodOf(tracker) === 'toggle' && todayS === 0
  return { s: 'kept', miss, at: e?.value?.updatedAt || e?.value?.createdAt }
}

// ---- status line ----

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
  // A measured reading prints in full — "Today: 2,000 ml", never "2k ml".
  return today != null ? `Today: ${formatReading(fromStored(today, scale), v.unit)}` : 'No value today'
}

// ---- the one-tap action shared by square rows and folder children ----

// Runs the item's resolved one-tap action. Mirrors the old square button:
// number/toggle → done|missed; number/other → its chosen preset (or open the
// detail when there is none to log); time → start/stop the clock (the store
// auto-stops another tracker's clock first); list/dataset → the composer;
// project → complete the next milestone.
function runTap(tracker, entries, item, running) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const v = tracker.value || {}
  const tapVal = resolveTap(tracker, item)
  if (substrate === 'number' && input === 'toggle') {
    const done = tapVal === 'done' && (todayValueScaled(entries) || 0) >= 1
    if (tapVal === 'missed') return logNumber(tracker, 0)
    return done ? untapToggle(tracker, entries) : tapToggle(tracker, entries)
  }
  if (substrate === 'number') {
    const preset = tapVal ? (v.presets || []).find((p) => p.id === tapVal) : null
    if (!preset) return openDetail(tracker.uri)
    haptic('light')
    return applyPreset(tracker, preset)
  }
  if (substrate === 'time') {
    haptic('light')
    if (running?.trackerUri === tracker.uri) return stopClock()
    return startClock(tracker, { category: (v.categories || [])[0] || null })
  }
  if (substrate === 'list') return openLogComposer(tracker.uri)
  if (substrate === 'dataset') return openFormComposer(tracker.uri)
  if (substrate === 'project') {
    const next = nextMilestone(tracker)
    return next ? toggleMilestone(tracker, next.id) : undefined
  }
  return openDetail(tracker.uri)
}

// The word on the right of a square row — what one tap will do.
function tapWord(tracker, entries, item, running) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const tapVal = resolveTap(tracker, item)
  if (substrate === 'time') return running?.trackerUri === tracker.uri ? 'Stop' : 'Start'
  if (substrate === 'number' && input === 'toggle') {
    if (tapVal === 'missed') return 'Missed'
    return (todayValueScaled(entries) || 0) >= 1 ? 'Done' : 'Mark done'
  }
  if (substrate === 'number') {
    const preset = tapVal ? (v.presets || []).find((p) => p.id === tapVal) : null
    return preset ? presetLabel(preset, scale, v.unit) : 'Open'
  }
  if (substrate === 'list') return 'Write'
  if (substrate === 'dataset') return 'Add row'
  if (substrate === 'project') return nextMilestone(tracker) ? 'Next' : 'Done'
  return 'Open'
}

// ---- rows ---------------------------------------------------------------

// The pinned banner for whatever clock is ticking, wherever its row sits (or if
// it's archived / filtered out of the arrangement).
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
    <Section label="Recording now">
      <Group>
        <Row
          units={2}
          onPress={() => openDetail(running.trackerUri)}
          label={tracker?.value?.name || 'Timer'}
          sub="running"
          value={formatClock(secs)}
          tone="accent"
          chevron
        />
        <Row units={2} onPress={stopNow} label="Stop and log" value={formatDuration(secs)} tone="quiet" />
      </Group>
    </Section>
  )
}

// The status line the mechanic cannot say itself — a goal reading, a running
// total, a milestone tally. Returns null whenever the mechanic row ALREADY
// prints it, because a third row per tracker saying "No value today" under a
// row that already says "Not yet" is repetition, not density: three open
// trackers filled 464px of a 570px body and this sheet fits two.
function extraStatus(tracker, entries, running) {
  const substrate = substrateOf(tracker)
  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    return `${rows.filter((m) => m.done).length}/${rows.length} milestones`
  }
  if (substrate === 'time') {
    if (running?.trackerUri === tracker.uri) return null // the band is the readout
    const secs = todayTimeSecs(entries)
    return secs > 0 ? `${formatDuration(secs)} today` : null
  }
  if (substrate === 'list' || substrate === 'dataset') {
    const today = entries.filter((e) => e.value?.date === todayLocalDate()).length
    if (today === 0) return null
    const word = substrate === 'dataset' ? (today === 1 ? 'row' : 'rows') : today === 1 ? 'entry' : 'entries'
    return `${today} ${word} today`
  }
  // number — only a GOAL adds something the mechanic's own value doesn't.
  const status = deriveGoalStatus(tracker, entries)
  return status.type !== 'none' && status.label ? status.label : null
}

// A square item: one row, one tap, one saved value.
function SquareRow({ tracker, entries, item, status }) {
  const { running } = useClock()
  useSecondTick(running?.trackerUri === tracker.uri)
  const v = tracker.value || {}
  const kept = status?.s === 'kept'
  const mark = kept ? (status.miss ? '×' : '✓') : null
  return (
    <Row
      units={2}
      onPress={() => runTap(tracker, entries, item, running)}
      label={v.name || 'Untitled'}
      sub={`${mark ? `${mark} · ` : ''}${statusText(tracker, entries, running)}`}
      value={tapWord(tracker, entries, item, running)}
      tone={kept ? 'quiet' : 'ink'}
    />
  )
}

// A full item: the tracker's own mechanic, its one-tap presets, and the status
// line. THE ROW IS THE CONTROL — the mechanic row saves on release, so there is
// no save button anywhere in this sheet.
function FullBlock({ tracker, entries }) {
  const { running } = useClock()
  const mine = running?.trackerUri === tracker.uri
  useSecondTick(mine)
  const busyRef = useRef(false)
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const name = v.name || 'Untitled'
  const sub = extraStatus(tracker, entries, running) || undefined

  // Connected trackers auto-track from another collection: they must never be
  // scrubbable (a manual write would be clobbered on the next sync), so they
  // hold their slot as a plain link row.
  if (hasConnection(tracker)) {
    return (
      <Row
        units={2}
        onPress={() => openDetail(tracker.uri)}
        label={name}
        sub={statusText(tracker, entries, running)}
        value="Auto"
        tone="quiet"
        chevron
      />
    )
  }

  const presets = substrate === 'number' && input !== 'toggle' ? v.presets || [] : []
  const categories = substrate === 'time' ? v.categories || [] : []
  // Category chips are hidden while THIS clock runs; with another tracker's
  // clock running, a start here switches (the store stops + logs the other one).
  const chips = []
  for (const p of presets) {
    chips.push(
      <Chip key={p.id || presetLabel(p, scale, v.unit)} onClick={() => applyPreset(tracker, p)}>
        {presetLabel(p, scale, v.unit)}
      </Chip>,
    )
  }
  if (!mine) {
    for (const c of categories) {
      chips.push(
        <Chip key={`cat-${c}`} onClick={() => startClock(tracker, { category: c })}>
          {c}
        </Chip>,
      )
    }
  }

  let mechanic = null

  if (substrate === 'time') {
    const stopNow = async () => {
      const logged = running ? elapsedSeconds(running.startedAt) : 0
      const res = await stopClock()
      if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
    }
    mechanic = (
      <RunningBand
        label={name}
        category={mine ? running?.category || undefined : undefined}
        running={mine}
        startedAt={mine ? running?.startedAt : null}
        idleLabel={running && !mine ? 'Hold to switch' : sub ? `${sub} · hold to start` : 'Hold to start'}
        // With category chips below, the strip closes the unit on its own rule
        // — the band goes bare so the chips hug their row (§C.6).
        className={chips.length > 0 ? 'g-u--bare' : undefined}
        onStart={() => startClock(tracker, { category: categories[0] || null })}
        onStop={stopNow}
      />
    )
  } else if (substrate === 'project') {
    const next = nextMilestone(tracker)
    // ONE verb for one action: home says "Mark done" on the identical row.
    mechanic = next ? (
      <Row units={2} onPress={() => toggleMilestone(tracker, next.id)} label={name} sub={next.title} value="Mark done" />
    ) : (
      <Row units={2} onPress={() => openDetail(tracker.uri)} label={name} value="All done" tone="accent" chevron />
    )
  } else if (substrate === 'dataset') {
    mechanic = (
      <Row units={2} onPress={() => openFormComposer(tracker.uri)} label={name} sub={sub} value="Add row" chevron />
    )
  } else if (substrate === 'list') {
    if (input === 'choice') {
      mechanic = <Row units={2} onPress={() => openLogComposer(tracker.uri)} label={name} sub={sub} value="Log" chevron />
    } else {
      // List entries APPEND (a fresh TID rkey per write), so a held Enter would
      // duplicate — unlike the idempotent Number upserts. Hence the busy latch.
      const commit = async (text) => {
        if (busyRef.current) return
        busyRef.current = true
        try {
          await addListEntry(tracker, { text })
        } finally {
          busyRef.current = false
        }
      }
      // The label row stays silent until entries exist ("2 entries today"),
      // and the jot speaks only the verb — the name is the row above it.
      mechanic = (
        <>
          <Row units={1} label={name} value={sub || null} tone="quiet" />
          <MarginJot placeholder="jot a line…" maxLength={3000} ariaLabel={`Write to ${name}`} onCommit={commit} />
        </>
      )
    }
  } else if (substrate === 'number' && input === 'toggle') {
    const done = (todayValueScaled(entries) || 0) >= 1
    mechanic = (
      <Toggle
        label={name}
        sub={sub}
        checked={done}
        onLabel="Done"
        offLabel="Not yet"
        onChange={(next) => (next ? tapToggle(tracker, entries) : untapToggle(tracker, entries))}
      />
    )
  } else if (substrate === 'number' && input === 'counter') {
    // entry.step is read as a REAL increment (the value the old ± stepper used)
    // and scaled here; the tap count is therefore counted IN STEPS.
    const step = Number(v.entry?.step) || 1
    const todayReal = fromStored(todayValueScaled(entries) || 0, scale)
    const taps = Math.max(0, Math.round(todayReal / step))
    mechanic = (
      <CounterRow tracker={tracker} label={name} taps={taps} step={step} scale={scale} />
    )
  } else if (substrate === 'number' && input === 'rating') {
    const r = v.rating || {}
    const rmin = Number.isFinite(r.min) ? r.min : 1
    const rmax = Number.isFinite(r.max) ? r.max : 5
    const words = []
    ;(r.labels || []).forEach((l, i) => {
      words[rmin + i] = l
    })
    const cur = todayValueScaled(entries)
    mechanic = (
      <Comb
        label={name}
        min={rmin}
        teeth={rmax}
        value={cur == null ? 0 : Math.round(fromStored(cur, scale))}
        words={words}
        placeholder="Rate"
        onCommit={(n) => logNumber(tracker, toStored(n, scale))}
      />
    )
  } else if (substrate === 'number') {
    const b = numberBounds(tracker, entries)
    const cur = todayValueScaled(entries)
    mechanic = (
      <ScrubRow
        label={name}
        sub={sub}
        value={cur == null ? b.min : cur}
        min={b.min}
        max={b.max}
        step={b.step}
        target={b.target}
        unit={v.unit || undefined}
        fine={(b.max - b.min) / b.step > 60}
        placeholder={cur == null ? 'Drag to log' : null}
        bare={chips.length > 0}
        format={(x) => `${formatStored(x, scale)}${v.unit ? ` ${v.unit}` : ''}`}
        parse={(s) => {
          const n = parseFloat(String(s).replace(/[^0-9.eE+-]/g, ''))
          return Number.isFinite(n) ? toStored(n, scale) : null
        }}
        onCommit={(n) => logNumber(tracker, n)}
      />
    )
  } else {
    // game / anything the sheet has no mechanic for — open its detail instead of
    // offering an input that the store would refuse.
    mechanic = <Row units={2} onPress={() => openDetail(tracker.uri)} label={name} value="Open" chevron />
  }

  return (
    <>
      {mechanic}
      {chips.length > 0 && <ChipStrip>{chips}</ChipStrip>}
    </>
  )
}

// Tap tempo over the serialized counter accumulator: every tap is a delta, so a
// rapid burst can't lose an increment (trackerStore chains them per day).
function CounterRow({ tracker, label, taps, step, scale }) {
  const prevRef = useRef(taps)
  useEffect(() => {
    prevRef.current = taps
  }, [taps])
  const onTap = (n) => {
    const d = n - prevRef.current
    prevRef.current = n
    if (d) stepCounter(tracker, toStored(d * step, scale))
  }
  // `typed={false}`: the "Type total" fallback opened a whole extra band under
  // every counter — a lone right-aligned button in an otherwise empty row. The
  // typed path for a counter lives on its detail screen; here the row is it.
  return <TapCounter label={label} count={taps} onTap={onTap} typed={false} placeholder="Tap to count" />
}

// A kept item: a row that says when it was settled and opens the tracker. It is
// pressable, so it is 2u — Row's own promotion, no `units` override (28px is
// under the touch minimum).
function KeptRow({ tracker, entries, status }) {
  const { running } = useClock()
  const mark = status?.miss ? '×' : '✓'
  const at = timeLabel(status?.at)
  const text = statusText(tracker, entries, running)
  return (
    <Row onPress={() => openDetail(tracker.uri)} title={text}>
      <span className="g-k g-trunc">
        <b>{tracker.value?.name || 'Untitled'}</b>
      </span>
      <span className="g-v g-v--q g-nowrap">{at ? `${mark} ${at}` : mark}</span>
      <span className="g-chev" aria-hidden="true">
        <ChevronRight size={14} />
      </span>
    </Row>
  )
}

// A folder holds its arranged slot; the head surfaces how many of its children
// still need the user, so a closed folder never hides open work.
function QuickFolder({ folder, byUri, entriesByTracker, statusByUri }) {
  const [open, setOpen] = useState(false)
  const children = (folder.items || []).map((c) => ({ item: c, tracker: byUri[c.uri] })).filter((x) => x.tracker)
  if (children.length === 0) return null
  const openInside = children.filter(({ tracker }) => statusByUri?.[tracker.uri]?.s === 'open').length
  return (
    <>
      <Row
        units={2}
        onPress={() => setOpen((o) => !o)}
        aria-expanded={open}
        label={`${folder.icon ? `${folder.icon} ` : ''}${folder.name || 'Folder'}`}
        sub={`${children.length} tracker${children.length === 1 ? '' : 's'}`}
        value={openInside > 0 ? `${openInside} open` : open ? 'Hide' : 'Show'}
        tone={openInside > 0 ? 'ink' : 'quiet'}
      />
      {open &&
        children.map(({ item, tracker }) => (
          <SquareRow
            key={tracker.uri}
            tracker={tracker}
            entries={entriesByTracker[tracker.uri] || []}
            item={item}
            status={statusByUri?.[tracker.uri]}
          />
        ))}
    </>
  )
}

// ---- the sheet ----------------------------------------------------------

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
  // arranged slot too, just without the still-open treatment.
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

  const renderItem = (it) => {
    if (it.type === 'folder') {
      return (
        <QuickFolder
          key={it.id}
          folder={it}
          byUri={byUri}
          entriesByTracker={entriesByTracker}
          statusByUri={statusByUri}
        />
      )
    }
    const t = byUri[it.uri]
    if (!t) return null
    const entries = entriesByTracker[it.uri] || []
    if (it.size === 'square') {
      return <SquareRow key={t.uri} tracker={t} entries={entries} item={it} status={statusByUri[t.uri]} />
    }
    return <FullBlock key={t.uri} tracker={t} entries={entries} />
  }

  // No footer. Every row in this sheet saves itself, so the sheet has no
  // primary action — and an ink-filled "Close" at the thumb made DISMISSING the
  // logging sheet its most prominent control, duplicating the ✕ in the head.
  // Customize is a tool, not content — it rides the head as a 44px mark beside
  // the ✕ so the first thing under the head is the still-open work.
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={isTonight() ? 'Tonight' : 'Today'}
      headerActions={
        active.length > 0 ? (
          <Btn
            variant="quiet"
            iconOnly
            icon={<SlidersHorizontal size={18} />}
            ariaLabel="Customize Quick Log"
            onClick={openQuickLogEdit}
          />
        ) : null
      }
    >
      {active.length === 0 ? (
        <EmptyState bare action={<Btn variant="primary" onClick={openCreate}>New tracker</Btn>}>
          Nothing to log yet. Make a tracker and it shows up here for one-tap entry.
        </EmptyState>
      ) : (
        <>
          {running && <RunningBanner running={running} />}

          <Section label={`${openCount} still open`}>
            <Group>{upperItems.map(renderItem)}</Group>
          </Section>

          {keptItems.length > 0 && (
            <Section
              label={`Kept today · ${keptItems.length}`}
              action={
                <Btn
                  size="sm"
                  variant="quiet"
                  aria-expanded={!keptCollapsed}
                  onClick={() => setKeptChoice(!keptCollapsed)}
                >
                  {keptCollapsed ? 'Show' : 'Hide'}
                </Btn>
              }
            >
              {!keptCollapsed && (
                <Group>
                  {keptItems.map((it) => {
                    const t = byUri[it.uri]
                    if (!t) return null
                    return (
                      <KeptRow
                        key={t.uri}
                        tracker={t}
                        entries={entriesByTracker[it.uri] || []}
                        status={statusByUri[t.uri]}
                      />
                    )
                  })}
                </Group>
              )}
            </Section>
          )}

          {/* Add-new lives after the work, not before it — ghost, because both
              chips create something that isn't there yet. */}
          <ChipStrip>
            <Chip ghost onClick={openCreate}>
              + Tracker
            </Chip>
            <Chip ghost onClick={() => openChallengeCreate()}>
              + Challenge
            </Chip>
          </ChipStrip>
        </>
      )}
    </Sheet>
  )
}
