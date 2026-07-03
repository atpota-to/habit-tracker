import { useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { Check, Plus, Minus, LayoutGrid, SlidersHorizontal, Folder, ChevronDown, PenLine, Table2 } from 'lucide-react'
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
} from '../state/trackerStore.js'
import { openCreate, openChallengeCreate, openDetail, openQuickLogEdit, openLogComposer, openFormComposer } from '../state/uiStore.js'
import { normalizeQuickLog, resolveLayout, resolveTap } from '../utils/quicklog.js'
import { todayLocalDate } from '../services/trackerService.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { fromStored, toStored, formatStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { haptic } from '../utils/haptics.js'
import { todayValueScaled } from '../utils/metrics.js'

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

// ---- per-substrate quick control (right side of a FULL row) ----

function ToggleQuick({ tracker, entries }) {
  const done = (todayValueScaled(entries) || 0) >= 1
  return (
    <button
      type="button"
      className={`ql-check${done ? ' done' : ''}`}
      onClick={() => (done ? untapToggle(tracker, entries) : tapToggle(tracker, entries))}
      aria-label={done ? 'Logged today — tap to clear' : 'Mark done today'}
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

// ---- status subtitle ----

function statusText(tracker, entries) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    return `${rows.filter((m) => m.done).length}/${rows.length} milestones`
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

function QuickRow({ tracker, entries }) {
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)
  const presets = substrate === 'number' && input !== 'toggle' ? tracker.value?.presets || [] : []
  const scale = tracker.value?.scale || 0
  return (
    <div className="ql-item" style={substrateStyle(substrate)}>
      <div
        className="ql-row"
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
          <div className="ql-sub">{statusText(tracker, entries)}</div>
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
    </div>
  )
}

// ---- compact one-tap square button ----

function QuickSquare({ tracker, entries, item }) {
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
    substrate === 'number' && input === 'toggle'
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
      className={`ql-square${done ? ' done' : ''}${flash ? ' flash' : ''}`}
      style={substrateStyle(substrate)}
      onClick={tap}
      title={v.name || 'Untitled'}
    >
      <span className="ql-square-glyph">
        <TrackerGlyph icon={v.icon} substrate={substrate} size={24} />
      </span>
      <span className="ql-square-name truncate">{v.name || 'Untitled'}</span>
      <span className="ql-square-sub truncate">{sub}</span>
      <AnimatePresence>
        {flash && (
          <motion.span
            className="ql-square-burst"
            initial={{ scale: 0.3, opacity: 0 }}
            animate={{ scale: 1, opacity: 1 }}
            exit={{ opacity: 0, scale: 1.5 }}
            transition={{ type: 'spring', stiffness: 500, damping: 18 }}
          >
            <Check size={26} strokeWidth={3} />
          </motion.span>
        )}
      </AnimatePresence>
    </button>
  )
}

// ---- collapsible folder of square buttons ----

function QuickFolder({ folder, byUri, entriesByTracker }) {
  const [open, setOpen] = useState(false)
  const children = (folder.items || []).map((c) => ({ item: c, tracker: byUri[c.uri] })).filter((x) => x.tracker)
  if (children.length === 0) return null
  return (
    <div className={`ql-folder${open ? ' open' : ''}`}>
      <button type="button" className="ql-folder-head" onClick={() => setOpen((o) => !o)}>
        <span className="ql-folder-glyph">
          {folder.icon ? <span className="glyph-emoji" style={{ fontSize: 18 }}>{folder.icon}</span> : <Folder size={18} />}
        </span>
        <span className="ql-folder-name truncate">{folder.name}</span>
        <span className="tiny muted">{children.length}</span>
        <ChevronDown size={16} className="ql-folder-chev" />
      </button>
      {open && (
        <div className="ql-grid ql-folder-grid">
          {children.map(({ item, tracker }) => (
            <QuickSquare key={tracker.uri} tracker={tracker} entries={entriesByTracker[tracker.uri] || []} item={item} />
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
  const active = trackers.filter((t) => !t.value?.archivedAt)
  const byUri = Object.fromEntries(active.map((t) => [t.uri, t]))
  const config = normalizeQuickLog(preferences?.value?.quickLog)
  const layout = resolveLayout(config, active)
  const blocks = toBlocks(layout)

  const footer = (
    <>
      <button className="btn btn-lg grow" onClick={() => openChallengeCreate()}>
        <Plus size={18} /> Challenge
      </button>
      <button className="btn btn-lg grow" onClick={openCreate}>
        <Plus size={18} /> Tracker
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title="Quick log" footer={active.length ? footer : null}>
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
            <span className="tiny muted">Tap to log</span>
            <button type="button" className="chip chip-ghost" onClick={openQuickLogEdit}>
              <SlidersHorizontal size={14} /> Customize
            </button>
          </div>
          <div className="ql-list">
            {blocks.map((b, i) => {
              if (b.type === 'grid') {
                return (
                  <div key={`grid-${i}`} className="ql-grid">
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
              return <QuickRow key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
            })}
          </div>
        </>
      )}
    </Sheet>
  )
}
