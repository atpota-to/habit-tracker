import { useState } from 'react'
import { Check, Plus, LayoutGrid, SlidersHorizontal, Folder, ChevronDown } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import EntryControl, { entryMethod, isBlockControl } from './LogControls.jsx'
import { kindStyle } from '../constants/kinds.js'
import { useTrackers, logValue, applyPreset, toggleMilestone, tapHabit, addLogbookEntry } from '../state/trackerStore.js'
import { openCreate, openChallengeCreate, openDetail, openQuickLogEdit } from '../state/uiStore.js'
import { normalizeQuickLog, resolveLayout, resolveTap } from '../utils/quicklog.js'
import { todayLocalDate } from '../services/trackerService.js'
import { fromStored, toStored, formatStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { todayState, todayValueScaled, habitStreak, habitPeriod, habitTarget, habitMultiPerDay, periodProgress, PERIOD_LABEL, PERIOD_THIS, targetCurrentScaled } from '../utils/metrics.js'

const stop = (e) => e.stopPropagation()

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  return `${p.op === 'add' ? '+' : ''}${formatStored(p.value || 0, scale)}${unit ? ` ${unit}` : ''}`
}

// ---- per-kind quick control (right side of a FULL row) ----

function HabitQuick({ tracker, entries }) {
  const period = habitPeriod(tracker)
  const target = habitTarget(tracker)
  const multi = habitMultiPerDay(tracker)
  const done = todayState(entries, period, target) === 'hit'
  return (
    <button
      type="button"
      className={`ql-check${done ? ' done' : ''}`}
      onClick={() => tapHabit(tracker, entries)}
      aria-label={done ? (multi ? 'Log another' : 'Logged today — tap to clear') : multi ? 'Log one' : 'Mark done today'}
    >
      {done || !multi ? <Check size={20} strokeWidth={2.8} /> : <Plus size={20} strokeWidth={2.8} />}
    </button>
  )
}

function NumericQuick({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const isSum = tracker.kind === 'target' && v.aggregation === 'sum'
  const [input, setInput] = useState('')
  const todayS = todayValueScaled(entries) || 0
  const submit = async () => {
    if (input === '') return
    const n = Number(input)
    if (Number.isNaN(n)) return
    const res = await logValue(tracker, isSum ? todayS + toStored(n, scale) : toStored(n, scale))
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

function LogbookQuick({ tracker }) {
  const [input, setInput] = useState('')
  const [busy, setBusy] = useState(false)
  // Guarded: logbook entries APPEND (fresh TID rkey each write), so a held
  // Enter key would create duplicates — unlike the idempotent numeric upserts.
  const submit = async () => {
    if (!input.trim() || busy) return
    setBusy(true)
    try {
      const res = await addLogbookEntry(tracker, { text: input })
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

function ProjectQuick({ tracker }) {
  const ms = tracker.value?.milestones || []
  const next = ms.find((m) => !m.done)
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

// ---- status subtitle ----

function statusText(tracker, entries) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  if (tracker.kind === 'habit') {
    const period = habitPeriod(tracker)
    const target = habitTarget(tracker)
    const multi = habitMultiPerDay(tracker)
    const st = todayState(entries, period, target)
    const now = PERIOD_THIS[period]
    if (target > 1) {
      const { count } = periodProgress(entries, period, target)
      return st === 'hit' ? `Done ${now} · ${count}/${target}` : `${count}/${target} ${now}`
    }
    if (multi) {
      const { count } = periodProgress(entries, period, target)
      return count > 0 ? `${count} ${now}` : `Not logged ${now}`
    }
    const s = habitStreak(entries, period, target)
    return st === 'hit' ? `Done ${now}` : st === 'miss' ? `Missed ${now}` : s > 0 ? `${s} ${PERIOD_LABEL[period]} streak` : `Not logged ${now}`
  }
  if (tracker.kind === 'target') {
    const cur = fromStored(targetCurrentScaled(entries, v.aggregation, v.startValue || 0), scale)
    const target = fromStored(v.targetValue || 0, scale)
    return `${formatNum(cur)} / ${formatNum(target)}${v.unit ? ` ${v.unit}` : ''}`
  }
  if (tracker.kind === 'average') {
    const today = todayValueScaled(entries)
    return today != null ? `Today: ${formatNum(fromStored(today, scale))}${v.unit ? ` ${v.unit}` : ''}` : 'No value today'
  }
  if (tracker.kind === 'logbook') {
    const today = entries.filter((e) => e.value?.date === todayLocalDate()).length
    return today > 0 ? `${today} ${today === 1 ? 'entry' : 'entries'} today` : 'Nothing logged today'
  }
  const ms = v.milestones || []
  return `${ms.filter((m) => m.done).length}/${ms.length} milestones`
}

function QuickRow({ tracker, entries }) {
  const kind = tracker.kind
  const numeric = kind === 'target' || kind === 'average'
  const presets = numeric ? tracker.value?.presets || [] : []
  const scale = tracker.value?.scale || 0
  // Alternative input methods: inline controls (dropdown/cycle) sit in the control
  // slot; a slider needs its own full-width row beneath the tracker line.
  const method = numeric ? entryMethod(tracker) : 'manual'
  const block = numeric && isBlockControl(method)
  return (
    <div className="ql-item" style={kindStyle(kind)}>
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
          <TrackerGlyph icon={tracker.value?.icon} kind={kind} size={18} />
        </div>
        <div className="ql-main">
          <div className="ql-name truncate">{tracker.value?.name || 'Untitled'}</div>
          <div className="ql-sub">{statusText(tracker, entries)}</div>
        </div>
        <div className="ql-control">
          {kind === 'habit' && <HabitQuick tracker={tracker} entries={entries} />}
          {numeric && method === 'manual' && <NumericQuick tracker={tracker} entries={entries} />}
          {numeric && !block && method !== 'manual' && (
            <span className="ql-alt" onClick={stop}>
              <EntryControl tracker={tracker} entries={entries} variant="quick" />
            </span>
          )}
          {kind === 'project' && <ProjectQuick tracker={tracker} />}
          {kind === 'logbook' && <LogbookQuick tracker={tracker} />}
        </div>
      </div>
      {block && (
        <div className="ql-entry" onClick={stop}>
          <EntryControl tracker={tracker} entries={entries} variant="quick" />
        </div>
      )}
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
  const kind = tracker.kind
  const v = tracker.value || {}
  const scale = v.scale || 0
  const [flash, setFlash] = useState(false)
  const tapVal = resolveTap(tracker, item)
  const numeric = kind === 'target' || kind === 'average'
  const preset = numeric && tapVal ? (v.presets || []).find((p) => p.id === tapVal) : null
  const period = kind === 'habit' ? habitPeriod(tracker) : 'daily'
  const target = kind === 'habit' ? habitTarget(tracker) : 1
  const multi = kind === 'habit' ? habitMultiPerDay(tracker) : false
  // "Done" highlight only when a habit's tap action is the (default) done toggle.
  const done = kind === 'habit' && tapVal === 'done' && todayState(entries, period, target) === 'hit'

  const tap = () => {
    if (kind === 'habit') {
      if (tapVal === 'missed') logValue(tracker, 0)
      else tapHabit(tracker, entries)
    } else if (kind === 'project') {
      const next = (v.milestones || []).find((m) => !m.done)
      if (!next) return
      toggleMilestone(tracker, next.id)
    } else {
      // numeric — needs a preset amount to log in one tap; otherwise open detail.
      if (!preset) return openDetail(tracker.uri)
      applyPreset(tracker, preset)
    }
    setFlash(true)
    setTimeout(() => setFlash(false), 420)
  }

  const sub =
    kind === 'habit'
      ? tapVal === 'missed'
        ? 'Missed'
        : done
          ? 'Done ✓'
          : target > 1
            ? `${periodProgress(entries, period, target).count}/${target}`
            : multi
              ? `${periodProgress(entries, period, target).count} logged`
              : 'Tap'
      : kind === 'project'
        ? 'Next'
        : kind === 'logbook'
          ? 'Write'
          : preset
            ? presetLabel(preset, scale, v.unit)
            : 'Open'

  return (
    <button
      type="button"
      className={`ql-square${done ? ' done' : ''}${flash ? ' flash' : ''}`}
      style={kindStyle(kind)}
      onClick={tap}
      title={v.name || 'Untitled'}
    >
      <span className="ql-square-glyph">
        <TrackerGlyph icon={v.icon} kind={kind} size={24} />
      </span>
      <span className="ql-square-name truncate">{v.name || 'Untitled'}</span>
      <span className="ql-square-sub truncate">{sub}</span>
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
