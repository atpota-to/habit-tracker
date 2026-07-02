import { useState, useEffect, useMemo, useRef } from 'react'
import { Check, X, Plus, Trash2, Archive, FolderPlus, Copy, Zap, History, StickyNote, Type, Pencil, Download, ChevronUp, ChevronDown } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import PresetEditor, { serializePresets, deserializePresets } from './PresetEditor.jsx'
import EntryControl, { entryMethod } from './LogControls.jsx'
import AdvancedSettings from './AdvancedSettings.jsx'
import GoalSettings from './GoalSettings.jsx'
import ProgressRing from './ProgressRing.jsx'
import Sparkline from './Sparkline.jsx'
import Heatmap from './Heatmap.jsx'
import { KIND_META, NUMERIC_ENTRY_KINDS, kindStyle } from '../constants/kinds.js'
import {
  useTrackers,
  logValue,
  applyPreset,
  clearDay,
  tapHabit,
  untapHabit,
  toggleMilestone,
  addMilestone,
  removeMilestone,
  renameMilestone,
  moveMilestone,
  setVisibility,
  toggleArchive,
  deleteTracker,
  updateTracker,
  copyTracker,
  toggleFolderMember,
  setQuickLogMode,
  addLogbookEntry,
  editLogbookEntry,
  deleteLogbookEntry,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import ConnectionForm from './ConnectionForm.jsx'
import { connectTracker, disconnectTracker, backfillConnectedTracker } from '../state/trackerStore.js'
import { openFolder, openDetail, openHistory } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { projectPercent } from '../services/trackerService.js'
import { fromStored, toStored, formatStored } from '../utils/scale.js'
import { targetPace, projectPace } from '../utils/pace.js'
import { formatNum, dayLabel, timeLabel } from '../utils/format.js'
import {
  todayState,
  todayValueScaled,
  habitStreak,
  habitPeriod,
  habitTarget,
  habitMultiPerDay,
  periodProgress,
  successCount,
  loggedPeriodCount,
  heatmapDays,
  PERIOD_LABEL,
  PERIOD_THIS,
  targetCurrentScaled,
  meanScaled,
  recentValues,
  entriesInScope,
} from '../utils/metrics.js'

const round2 = (n) => Math.round(n * 100) / 100
const round3 = (n) => Math.round(n * 1000) / 1000
function targetFraction(current, start, target, direction) {
  const denom = direction === 'increase' ? target - start : start - target
  const numer = direction === 'increase' ? current - start : start - current
  if (denom === 0) return current >= target ? 1 : 0
  return Math.max(0, Math.min(1, numer / denom))
}

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  const num = formatStored(p.value || 0, scale)
  return `${p.op === 'add' ? '+' : ''}${num}${unit ? ` ${unit}` : ''}`
}

function Stat({ val, label }) {
  return (
    <div className="stat">
      <div className="stat-val tnum">{val}</div>
      <div className="stat-label">{label}</div>
    </div>
  )
}

function RecentList({ entries, scale, unit }) {
  if (!entries.length) return null
  return (
    <div>
      <div className="small muted" style={{ marginBottom: 6 }}>
        Recent
      </div>
      <div className="ms-list">
        {entries.map((e) => (
          <div key={e.value.date} className="ms-item">
            <span className="ms-text small secondary">{dayLabel(e.value.date)}</span>
            <span className="tnum strong">
              {formatNum(round3(fromStored(e.value.value || 0, scale)))}
              {unit ? ` ${unit}` : ''}
            </span>
          </div>
        ))}
      </div>
    </div>
  )
}

export default function TrackerDetailSheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []

  // Lifted so the bottom action bar shares state with the sheet; reset per uri.
  const [numInput, setNumInput] = useState('')
  const [msInput, setMsInput] = useState('')
  const [confirm, setConfirm] = useState(false)
  // Optional note attached to the next log; the field stays collapsed until the
  // user opens it, keeping the thumb-first entry bar uncluttered by default.
  const [note, setNote] = useState('')
  const [noteOpen, setNoteOpen] = useState(false)
  // Logbook composer (the sticky bottom bar for logbook trackers).
  const [pageText, setPageText] = useState('')
  const [pageTitle, setPageTitle] = useState('')
  const [titleOpen, setTitleOpen] = useState(false)
  const submitBusy = useRef(false)
  useEffect(() => {
    setNumInput('')
    setMsInput('')
    setConfirm(false)
    setNote('')
    setNoteOpen(false)
    setPageText('')
    setPageTitle('')
    setTitleOpen(false)
  }, [uri])
  const noteVal = note.trim()
  const clearNote = () => {
    setNote('')
    setNoteOpen(false)
  }

  // ---- thumb-first bottom action bar (primary data entry) ----
  // Connected trackers are auto-tracked (read-only) and archived trackers are
  // retired (the store refuses their writes too) — no manual entry bar.
  let footer = null
  const archivedTracker = !!tracker?.value?.archivedAt
  // Optional note field, shared by every entry kind's footer. The full-width
  // input row sits above the log controls (like the preset bar); the toggle
  // button lives inline among the action buttons and lights up once a note is
  // typed. Only used by the entry footers below (project logs milestones).
  const noteBar = noteOpen && (
    <div className="note-bar">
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
  )
  const noteToggle = (
    <button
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
  if (tracker && !hasConnection(tracker) && !archivedTracker) {
    const kind = tracker.kind
    const v = tracker.value || {}
    const scale = v.scale || 0
    if (kind === 'habit') {
      const period = habitPeriod(tracker)
      const target = habitTarget(tracker)
      const multi = habitMultiPerDay(tracker)
      const counted = target > 1
      const hit = todayState(entries, period, target) === 'hit'
      const { count } = periodProgress(entries, period, target)
      const today = todayValueScaled(entries)
      const loggedToday = today !== undefined
      const primaryLabel = multi ? (hit ? `Log another · ${count}${counted ? `/${target}` : ''}` : `Log one${counted ? ` · ${count}/${target}` : ''}`) : hit ? 'Done ✓' : 'Done'
      // Primary action (Done) is LAST so it sits on the right for right-handers
      // (and mirrors to the left via [data-hand=left] .sheet-foot row-reverse).
      const logMissed = async () => {
        const res = await logValue(tracker, 0, { note: noteVal || undefined })
        if (res?.ok !== false) clearNote()
      }
      const tap = async () => {
        const res = await tapHabit(tracker, entries, { note: noteVal || undefined })
        if (res?.ok !== false) clearNote()
      }
      footer = (
        <>
          {noteBar}
          {loggedToday && (
            <button className="btn btn-lg btn-ghost" onClick={() => clearDay(tracker)}>
              Clear
            </button>
          )}
          {noteToggle}
          {multi && today > 0 ? (
            <button className="btn btn-lg" onClick={() => untapHabit(tracker, entries)} aria-label="Remove one">
              −1
            </button>
          ) : (
            <button className="btn btn-lg" onClick={logMissed}>
              Missed
            </button>
          )}
          <button className={`btn btn-lg grow${hit ? ' btn-primary' : ''}`} onClick={tap}>
            {primaryLabel}
          </button>
        </>
      )
    } else if (kind === 'target' || kind === 'average') {
      const isSum = kind === 'target' && v.aggregation === 'sum'
      const todayS = todayValueScaled(entries) || 0
      const presets = v.presets || []
      const method = entryMethod(tracker)
      const submit = async () => {
        if (numInput === '') return
        const n = Number(numInput)
        if (Number.isNaN(n)) return
        const res = await logValue(tracker, isSum ? todayS + toStored(n, scale) : toStored(n, scale), { note: noteVal || undefined })
        if (res?.ok !== false) {
          setNumInput('') // keep the input if a guardrail blocked it
          clearNote()
        }
      }
      const logPreset = async (p) => {
        const res = await applyPreset(tracker, p, noteVal || undefined)
        if (res?.ok !== false) clearNote()
      }
      const presetBar = presets.length > 0 && (
        <div className="preset-bar">
          {presets.map((p) => (
            <button key={p.id || presetLabel(p, scale, v.unit)} className="chip preset-chip" onClick={() => logPreset(p)}>
              {presetLabel(p, scale, v.unit)}
            </button>
          ))}
        </div>
      )
      footer =
        method === 'manual' ? (
          <>
            {noteBar}
            {presetBar}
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
        ) : (
          <>
            {noteBar}
            {presetBar}
            {noteToggle}
            <EntryControl tracker={tracker} entries={entries} variant="footer" note={noteVal || undefined} onLogged={clearNote} />
          </>
        )
    } else if (kind === 'project') {
      const add = () => {
        const t = msInput.trim()
        if (!t) return
        addMilestone(tracker, t)
        setMsInput('')
      }
      footer = (
        <>
          <input
            className="input grow"
            placeholder="Add a milestone"
            value={msInput}
            onChange={(e) => setMsInput(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), add())}
          />
          <button className="btn btn-primary btn-lg" onClick={add} disabled={!msInput.trim()} aria-label="Add milestone">
            <Plus size={18} />
          </button>
        </>
      )
    } else if (kind === 'logbook') {
      // Guarded against repeat submits (held Cmd+Enter): logbook writes append
      // fresh TID-rkey records, so a double fire would duplicate the page.
      const add = async () => {
        if (submitBusy.current) return
        submitBusy.current = true
        try {
          const res = await addLogbookEntry(tracker, { text: pageText, title: pageTitle })
          if (res?.ok) {
            setPageText('')
            setPageTitle('')
            setTitleOpen(false)
          }
        } finally {
          submitBusy.current = false
        }
      }
      footer = (
        <>
          {titleOpen && (
            <div className="note-bar">
              <input
                className="input grow"
                placeholder="Title (optional)"
                value={pageTitle}
                onChange={(e) => setPageTitle(e.target.value)}
                onKeyDown={(e) => e.key === 'Escape' && setTitleOpen(false)}
                maxLength={200}
                autoFocus
              />
            </div>
          )}
          <button
            type="button"
            className={`btn btn-lg btn-note${pageTitle.trim() ? ' active' : ''}`}
            onClick={() => setTitleOpen((o) => !o)}
            aria-label={titleOpen ? 'Hide title' : 'Add a title'}
            aria-pressed={titleOpen}
            title="Add a title"
          >
            <Type size={20} />
          </button>
          <textarea
            className="input grow logbook-composer"
            rows={1}
            placeholder="Write an entry…"
            value={pageText}
            onChange={(e) => setPageText(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && (e.metaKey || e.ctrlKey) && add()}
            maxLength={3000}
          />
          <button className="btn btn-primary btn-lg" onClick={add} disabled={!pageText.trim()}>
            Add
          </button>
        </>
      )
    }
  }

  return (
    <Sheet open={open} onClose={onClose} title={tracker?.value?.name || 'Tracker'} footer={footer}>
      {tracker && (
        <div className="stack gap-16" style={kindStyle(tracker.kind)}>
          <div className="detail-hero">
            <div className="tcard-icon">
              <TrackerGlyph icon={tracker.value?.icon} kind={tracker.kind} size={22} />
            </div>
            <div className="grow">
              <div className="tcard-kind">{KIND_META[tracker.kind].label}</div>
              {tracker.value?.description && <div className="small secondary">{tracker.value.description}</div>}
              {tracker.value?.source?.uri && (
                <div className="tiny muted" style={{ marginTop: 2 }}>
                  Copied from {tracker.value.source.handle ? `@${tracker.value.source.handle}` : 'another user'}
                </div>
              )}
              {hasConnection(tracker) && (
                <div className="conn-tag" style={{ marginTop: 4 }}>
                  <Zap size={12} /> Auto-tracked from {tracker.value.connection.collection}
                </div>
              )}
              {archivedTracker && (
                <div className="tiny muted" style={{ marginTop: 4 }}>
                  <Archive size={11} style={{ verticalAlign: -1, marginRight: 4 }} />
                  Archived — unarchive below to log again.
                </div>
              )}
            </div>
            <span
              className={`vis-dot${tracker.value?.visibility === 'public' ? ' public' : ''}`}
              title={tracker.value?.visibility === 'public' ? 'Public' : 'Unlisted'}
            />
          </div>

          {tracker.kind === 'habit' && <HabitDetail entries={entries} period={habitPeriod(tracker)} target={habitTarget(tracker)} />}
          {tracker.kind === 'target' && <TargetDetail tracker={tracker} entries={entries} />}
          {tracker.kind === 'average' && <AverageDetail tracker={tracker} entries={entries} />}
          {tracker.kind === 'project' && <ProjectDetail tracker={tracker} />}
          {tracker.kind === 'logbook' && <LogbookDetail tracker={tracker} entries={entries} />}

          {tracker.kind !== 'project' && tracker.kind !== 'logbook' && entries.length > 0 && (
            <button className="btn btn-block" onClick={() => openHistory(tracker.uri)}>
              <History size={16} /> View log history ({entries.length})
            </button>
          )}

          <Settings tracker={tracker} onClose={onClose} confirm={confirm} setConfirm={setConfirm} />
        </div>
      )}
    </Sheet>
  )
}

function HabitDetail({ entries, period = 'daily', target = 1 }) {
  const streak = habitStreak(entries, period, target)
  const done = successCount(entries, period, target)
  const total = loggedPeriodCount(entries, period)
  const rate = total ? Math.round((done / total) * 100) : 0
  const unit = PERIOD_LABEL[period]
  const { count } = periodProgress(entries, period, target)
  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={streak} label={`${unit} streak`} />
        {target > 1 ? <Stat val={`${count}/${target}`} label={PERIOD_THIS[period]} /> : <Stat val={done} label={`${unit}s done`} />}
        <Stat val={`${rate}%`} label="success" />
      </div>
      <div>
        <div className="row spread" style={{ marginBottom: 8 }}>
          <span className="small muted">Last 14 weeks</span>
          <span className="heatmap-legend">
            less <span className="hm-cell" /> <span className="hm-cell" style={{ background: 'var(--k)' }} /> more
          </span>
        </div>
        <Heatmap days={heatmapDays(entries, 14)} />
      </div>
    </div>
  )
}

function TargetDetail({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const cur = fromStored(targetCurrentScaled(entries, v.aggregation, v.startValue || 0), scale)
  const target = fromStored(v.targetValue || 0, scale)
  const start = fromStored(v.startValue || 0, scale)
  const frac = targetFraction(cur, start, target, v.direction || 'increase')
  const pace = targetPace({
    startValue: start,
    targetValue: target,
    startDate: v.startDate,
    targetDate: v.targetDate,
    direction: v.direction || 'increase',
    current: cur,
  })
  const recent = [...entries].slice(-8).reverse()
  return (
    <div className="stack">
      <div className="row spread" style={{ alignItems: 'flex-end' }}>
        <div className="metric">
          <span className="metric-value tnum">{formatNum(cur)}</span>
          <span className="metric-unit">
            / {formatNum(target)} {v.unit || ''}
          </span>
        </div>
        {pace.hasPace && <span className={`pace-chip ${pace.onPace ? 'on' : 'off'}`}>{pace.onPace ? 'on track' : 'behind'}</span>}
      </div>
      <div className="progress">
        <div className="progress-bar" style={{ width: `${Math.round(frac * 100)}%` }} />
      </div>
      {pace.hasPace && (
        <div className="small muted">
          {pace.onPace ? 'Ahead of' : 'Behind'} pace by {formatNum(Math.abs(round2(pace.deltaFromExpected)))} {v.unit || ''} · projected ≈{' '}
          {formatNum(round2(pace.projectedFinishValue))} {v.unit || ''}
        </div>
      )}
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </div>
  )
}

function AverageDetail({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const current = fromStored(meanScaled(entriesInScope(entries, v)), scale)
  const overall = fromStored(meanScaled(entries), scale)
  const target = v.target != null ? fromStored(v.target, scale) : null
  const pts = recentValues(entries, 30).map((s) => fromStored(s, scale))
  const recent = [...entries].slice(-8).reverse()
  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={formatNum(round2(current))} label={`${v.scope === 'current' ? 'current' : 'overall'} avg`} />
        <Stat val={formatNum(round2(overall))} label="all-time" />
        <Stat val={target != null ? formatNum(target) : 'none'} label="goal" />
      </div>
      {pts.length > 1 && <Sparkline points={pts} goal={target != null ? target : undefined} height={64} />}
      <RecentList entries={recent} scale={scale} unit={v.unit} />
    </div>
  )
}

// One milestone row in edit mode: reorder arrows, an inline rename input
// (commits on blur/Enter), and remove. Rename state is local per row so typing
// doesn't write through until committed.
function MilestoneEditRow({ tracker, m, first, last }) {
  const [title, setTitle] = useState(m.title)
  useEffect(() => setTitle(m.title), [m.title])
  const commit = () => {
    const t = title.trim()
    if (t && t !== m.title) renameMilestone(tracker, m.id, t)
    else setTitle(m.title) // empty/unchanged → snap back
  }
  return (
    <div className="ms-item">
      <div className="col" style={{ gap: 0 }}>
        <button className="ms-move" onClick={() => moveMilestone(tracker, m.id, -1)} disabled={first} aria-label="Move up">
          <ChevronUp size={14} />
        </button>
        <button className="ms-move" onClick={() => moveMilestone(tracker, m.id, 1)} disabled={last} aria-label="Move down">
          <ChevronDown size={14} />
        </button>
      </div>
      <input
        className="input grow"
        value={title}
        onChange={(e) => setTitle(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => e.key === 'Enter' && e.currentTarget.blur()}
        maxLength={200}
        aria-label="Milestone title"
      />
      <button className="btn btn-icon btn-ghost danger-text" onClick={() => removeMilestone(tracker, m.id)} aria-label="Remove milestone">
        <Trash2 size={15} />
      </button>
    </div>
  )
}

function ProjectDetail({ tracker }) {
  const v = tracker.value || {}
  const ms = v.milestones || []
  const pct = projectPercent(v)
  const pace = projectPace({ startDate: v.startDate, targetDate: v.targetDate, actualPct: pct })
  const [editing, setEditing] = useState(false)
  useEffect(() => setEditing(false), [tracker.uri])
  return (
    <div className="stack">
      <div className="row" style={{ gap: 14 }}>
        <ProgressRing value={pct} size={64} stroke={6}>
          <span className="pct tnum">{Math.round(pct * 100)}%</span>
        </ProgressRing>
        <div className="grow">
          <div className="strong">
            {ms.filter((m) => m.done).length} of {ms.length} done
          </div>
          {pace.hasPace && (
            <span className={`pace-chip ${pace.onPace ? 'on' : 'off'}`} style={{ marginTop: 6 }}>
              {pace.onPace ? 'on track' : 'behind'}
            </span>
          )}
        </div>
        {ms.length > 0 && (
          <button className="linklike" onClick={() => setEditing((o) => !o)} aria-pressed={editing}>
            {editing ? 'Done editing' : 'Edit list'}
          </button>
        )}
      </div>
      <div className="ms-list">
        {editing
          ? ms.map((m, i) => <MilestoneEditRow key={m.id} tracker={tracker} m={m} first={i === 0} last={i === ms.length - 1} />)
          : ms.map((m) => (
              <div key={m.id} className={`ms-item${m.done ? ' done' : ''}`}>
                <button className={`ms-check${m.done ? ' done' : ''}`} onClick={() => toggleMilestone(tracker, m.id)} aria-label="Toggle milestone">
                  <Check size={15} strokeWidth={3} />
                </button>
                <span className="ms-text">{m.title}</span>
                <button className="btn btn-icon btn-ghost" onClick={() => removeMilestone(tracker, m.id)} aria-label="Remove">
                  <X size={15} />
                </button>
              </div>
            ))}
        {ms.length === 0 && <div className="muted small">No milestones yet. Add one below.</div>}
      </div>
    </div>
  )
}

// ---- logbook timeline (the detail body for kind 'logbook') ----

const INITIAL_PAGES = 25

function LogbookEditRow({ tracker, entry, onDone }) {
  const [text, setText] = useState(entry.value?.note || '')
  const [title, setTitle] = useState(entry.value?.title || '')
  const save = async () => {
    const res = await editLogbookEntry(tracker, entry, { text, title })
    if (res?.ok !== false) onDone()
  }
  return (
    <div className="hist-edit stack">
      <input className="input" placeholder="Title (optional)" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={200} />
      <textarea className="textarea" rows={3} value={text} onChange={(e) => setText(e.target.value)} maxLength={3000} autoFocus />
      <div className="row" style={{ gap: 8 }}>
        <button className="btn grow" onClick={onDone}>
          Cancel
        </button>
        <button className="btn btn-primary grow" onClick={save} disabled={!text.trim()}>
          Save
        </button>
      </div>
    </div>
  )
}

function LogbookPage({ tracker, entry, editing, onEdit, confirming, onDelete, onConfirmDelete, onCancelConfirm, onCancel }) {
  const v = entry.value || {}
  if (editing) {
    return (
      <div className="lb-item editing">
        <LogbookEditRow tracker={tracker} entry={entry} onDone={onCancel} />
      </div>
    )
  }
  return (
    <div className="lb-item">
      <div className="lb-head">
        <span className="lb-time tnum">{v.createdAt ? timeLabel(v.createdAt) : ''}</span>
        <span className="grow" />
        {confirming ? (
          <div className="hist-actions">
            <button className="btn btn-icon btn-ghost" onClick={onCancelConfirm} aria-label="Cancel delete">
              <X size={15} />
            </button>
            <button className="btn btn-icon btn-danger" onClick={onConfirmDelete} aria-label="Confirm delete">
              <Check size={15} strokeWidth={3} />
            </button>
          </div>
        ) : (
          <div className="hist-actions">
            <button className="btn btn-icon btn-ghost" onClick={onEdit} aria-label="Edit entry">
              <Pencil size={14} />
            </button>
            <button className="btn btn-icon btn-ghost danger-text" onClick={onDelete} aria-label="Delete entry">
              <Trash2 size={14} />
            </button>
          </div>
        )}
      </div>
      {v.title && <div className="lb-title">{v.title}</div>}
      <div className="lb-text">{v.note}</div>
    </div>
  )
}

function LogbookDetail({ tracker, entries }) {
  const [showAll, setShowAll] = useState(false)
  const [editRkey, setEditRkey] = useState(null)
  const [confirmRkey, setConfirmRkey] = useState(null)
  useEffect(() => {
    setShowAll(false)
    setEditRkey(null)
    setConfirmRkey(null)
  }, [tracker.uri])

  // Memoized: the composer state lives in the parent sheet, so this body
  // re-renders on every keystroke — don't re-reverse/regroup the whole book.
  const { days, streak, total, groups } = useMemo(() => {
    const rows = [...entries].reverse() // stored oldest-first → timeline newest-first
    const shown = showAll ? rows : rows.slice(0, INITIAL_PAGES)
    const groups = []
    const byDate = {}
    for (const e of shown) {
      const d = e.value?.date
      if (!d) continue // malformed page (third-party write) — no day to file it under
      if (!byDate[d]) {
        byDate[d] = { date: d, items: [] }
        groups.push(byDate[d])
      }
      byDate[d].items.push(e)
    }
    return {
      days: new Set(entries.map((e) => e.value?.date)).size,
      streak: habitStreak(entries, 'daily', 1),
      total: rows.length,
      groups,
    }
  }, [entries, showAll])

  return (
    <div className="stack">
      <div className="detail-stats">
        <Stat val={entries.length} label={entries.length === 1 ? 'entry' : 'entries'} />
        <Stat val={days} label={days === 1 ? 'day' : 'days'} />
        <Stat val={streak} label="day streak" />
      </div>
      {entries.length === 0 ? (
        <div className="muted small" style={{ padding: '18px 0', textAlign: 'center' }}>
          Nothing logged yet. Write your first entry below — it all stays in your PDS.
        </div>
      ) : (
        <div className="lb-timeline">
          {groups.map((g) => (
            <div key={g.date} className="lb-day">
              <div className="lb-day-label">{dayLabel(g.date)}</div>
              {g.items.map((e) => (
                <LogbookPage
                  key={e.rkey}
                  tracker={tracker}
                  entry={e}
                  editing={editRkey === e.rkey}
                  onEdit={() => {
                    setConfirmRkey(null)
                    setEditRkey(e.rkey)
                  }}
                  confirming={confirmRkey === e.rkey}
                  onDelete={() => {
                    setEditRkey(null)
                    setConfirmRkey(e.rkey)
                  }}
                  onConfirmDelete={async () => {
                    await deleteLogbookEntry(tracker, e)
                    setConfirmRkey(null)
                  }}
                  onCancelConfirm={() => setConfirmRkey(null)}
                  onCancel={() => setEditRkey(null)}
                />
              ))}
            </div>
          ))}
          {!showAll && total > INITIAL_PAGES && (
            <button className="btn btn-block" onClick={() => setShowAll(true)}>
              <History size={16} /> Show all {total} entries
            </button>
          )}
        </div>
      )}
    </div>
  )
}

function PresetSettings({ tracker }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const [rows, setRows] = useState(() => deserializePresets(v.presets, scale))
  const [dirty, setDirty] = useState(false)
  useEffect(() => {
    setRows(deserializePresets(tracker.value?.presets, tracker.value?.scale || 0))
    setDirty(false)
  }, [tracker.uri])
  const save = () => {
    updateTracker(tracker, { presets: serializePresets(rows, scale) })
    setDirty(false)
    pushToast('Presets saved', 'success')
  }
  return (
    <div className="field">
      <label>Quick-log presets</label>
      <PresetEditor
        presets={rows}
        onChange={(next) => {
          setRows(next)
          setDirty(true)
        }}
        unit={v.unit}
      />
      {dirty && (
        <button className="btn btn-primary" onClick={save} style={{ marginTop: 8 }}>
          Save presets
        </button>
      )}
    </div>
  )
}

// Connect / edit / disconnect an auto-tracking source for a tracker.
function ConnectionSettings({ tracker }) {
  const connected = hasConnection(tracker)
  const scale = tracker.value?.scale || 0
  const conn = tracker.value?.connection
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(null)
  const [saving, setSaving] = useState(false)
  const [backfilling, setBackfilling] = useState(false)
  useEffect(() => {
    setEditing(false)
    setDraft(null)
  }, [tracker.uri])

  const save = async () => {
    const c = cleanConnection(draft)
    if (!c) {
      pushToast('Pick a collection to connect.')
      return
    }
    setSaving(true)
    try {
      await connectTracker(tracker, c)
      setEditing(false)
      pushToast('Connected — auto-tracking on.', 'success')
    } finally {
      setSaving(false)
    }
  }
  const remove = async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected — your logged data stays.', 'success')
  }
  const backfill = async () => {
    setBackfilling(true)
    try {
      const res = await backfillConnectedTracker(tracker)
      if (res?.ok) {
        pushToast(res.changed ? `Backfilled ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ' (capped)' : ''}.` : 'Already up to date.', 'success')
      } else {
        pushToast('Backfill failed — try again.')
      }
    } finally {
      setBackfilling(false)
    }
  }

  return (
    <div className="field">
      <label>Auto-tracking</label>
      {connected && !editing && (
        <div className="stack" style={{ gap: 8 }}>
          <div className="conn-tag">
            <Zap size={12} /> {conn.collection}
            <span className="muted"> · {conn.metric || 'count'}</span>
          </div>
          <div className="row wrap" style={{ gap: 8 }}>
            <button className="btn" onClick={() => { setDraft({ ...conn }); setEditing(true) }}>
              Edit
            </button>
            <button className="btn" onClick={backfill} disabled={backfilling}>
              {backfilling ? 'Backfilling…' : conn.backfilledAt ? 'Re-backfill' : 'Backfill history'}
            </button>
            <button className="btn danger-text" onClick={remove}>
              Disconnect
            </button>
          </div>
          <p className="tiny muted">
            New days sync automatically when you open the app. <strong>Backfill history</strong> is a one-off import of your past{' '}
            {conn.collection.split('.').pop()} records from before you connected — it runs in the background and is flagged so it can be kept out of feeds.
            {conn.backfilledAt ? ' Last backfilled recently.' : ''}
          </p>
        </div>
      )}
      {!connected && !editing && (
        <button className="chip chip-ghost" onClick={() => { setDraft({ metric: 'count', dateField: 'createdAt' }); setEditing(true) }}>
          <Zap size={13} /> Connect a lexicon
        </button>
      )}
      {editing && (
        <div className="stack" style={{ gap: 12 }}>
          <ConnectionForm value={draft} onChange={setDraft} scale={scale} />
          <div className="row" style={{ gap: 8 }}>
            <button className="btn btn-ghost grow" onClick={() => setEditing(false)} disabled={saving}>
              Cancel
            </button>
            <button className="btn btn-primary grow" onClick={save} disabled={saving || !draft?.collection}>
              {saving ? 'Connecting…' : 'Connect'}
            </button>
          </div>
        </div>
      )}
      <p className="tiny muted" style={{ marginTop: 6 }}>
        Auto-tracked trackers pull their data from another record type in your PDS; manual logging is turned off while connected.
      </p>
    </div>
  )
}

// Editable name + description — the create sheet sets them, this keeps them
// editable afterwards (dirty → Save, like presets).
function DetailsSettings({ tracker }) {
  const v = tracker.value || {}
  const [name, setName] = useState(v.name || '')
  const [desc, setDesc] = useState(v.description || '')
  const [dirty, setDirty] = useState(false)
  useEffect(() => {
    setName(tracker.value?.name || '')
    setDesc(tracker.value?.description || '')
    setDirty(false)
  }, [tracker.uri])
  const save = () => {
    if (!name.trim()) return
    updateTracker(tracker, { name: name.trim(), description: desc.trim() || undefined })
    setDirty(false)
    pushToast('Details saved', 'success')
  }
  const touch = (fn) => (val) => {
    fn(val)
    setDirty(true)
  }
  return (
    <>
      <div className="field">
        <label>Name</label>
        <input className="input" value={name} onChange={(e) => touch(setName)(e.target.value)} maxLength={100} />
      </div>
      <div className="field">
        <label>Description</label>
        <textarea
          className="textarea"
          rows={2}
          value={desc}
          onChange={(e) => touch(setDesc)(e.target.value)}
          placeholder="What is this tracking, and why?"
          maxLength={1000}
        />
        {dirty && (
          <button className="btn btn-primary" onClick={save} disabled={!name.trim()} style={{ marginTop: 8 }}>
            Save details
          </button>
        )}
      </div>
    </>
  )
}

function Settings({ tracker, onClose, confirm, setConfirm }) {
  const { folders, preferences, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const numeric = tracker.kind === 'target' || tracker.kind === 'average'
  const connectable = NUMERIC_ENTRY_KINDS.includes(tracker.kind)
  const entryCount = (entriesByTracker[tracker.uri] || []).length
  const qlMode = quickLogModeFor(normalizeQuickLog(preferences?.value?.quickLog), tracker.uri)
  const noPresets = numeric && !(v.presets && v.presets.length)
  const doCopy = async () => {
    const t = await copyTracker(tracker.kind, v)
    pushToast('Copied to a new tracker', 'success')
    onClose()
    openDetail(t.uri)
  }
  const doExport = (format) => {
    const list = entriesByTracker[tracker.uri] || []
    if (format === 'csv') exportTrackerCsv(tracker, list)
    else exportTrackerJson(tracker, list)
    pushToast('Export downloaded', 'success')
  }
  return (
    <div className="stack rule-top" style={{ gap: 10, paddingTop: 14 }}>
      <div className="small strong secondary">Settings</div>
      <DetailsSettings tracker={tracker} />
      <div className="field">
        <label>Icon</label>
        <EmojiPicker value={v.icon || ''} onChange={(val) => updateTracker(tracker, { icon: val || undefined })} kind={tracker.kind} />
      </div>
      <GoalSettings tracker={tracker} />
      <div className="field">
        <label>Quick Log</label>
        <Segmented
          value={qlMode}
          onChange={(val) => setQuickLogMode(tracker.uri, val)}
          options={[
            { value: 'off', label: 'Off' },
            { value: 'full', label: 'Full' },
            { value: 'square', label: 'Square' },
          ]}
        />
        <p className="tiny muted">
          Whether this tracker appears in the Quick Log sheet. <strong>Full</strong> shows status and inputs; <strong>Square</strong> is a
          one-tap button.
          {qlMode === 'square' && noPresets ? ' Add a quick-log preset above so a square button can log an amount in one tap.' : ''}
          {' '}Reorder and group buttons from the Quick Log sheet’s Customize menu.
        </p>
      </div>
      {numeric && !hasConnection(tracker) && <PresetSettings tracker={tracker} />}
      {numeric && !hasConnection(tracker) && <AdvancedSettings tracker={tracker} />}
      {connectable && <ConnectionSettings tracker={tracker} />}
      <div className="field">
        <label>Folders</label>
        <div className="row wrap" style={{ gap: 8 }}>
          {folders.map((f) => {
            const on = (f.value?.members || []).includes(tracker.uri)
            return (
              <button
                key={f.uri}
                className={`chip${on ? ' chip-active' : ''}`}
                onClick={() => toggleFolderMember(f, tracker.uri)}
              >
                <span className="chip-glyph">
                  <TrackerGlyph icon={f.value?.icon} kind="project" size={13} />
                </span>
                <span>{f.value?.name || 'Folder'}</span>
                {on && <Check size={12} strokeWidth={3} />}
              </button>
            )
          })}
          <button className="chip chip-ghost" onClick={() => openFolder(null)}>
            <FolderPlus size={13} /> New
          </button>
        </div>
      </div>
      <div className="field">
        <label>Visibility</label>
        <Segmented
          value={v.visibility === 'public' ? 'public' : 'unlisted'}
          onChange={(val) => setVisibility(tracker, val)}
          options={[
            { value: 'unlisted', label: 'Unlisted' },
            { value: 'public', label: 'Public' },
          ]}
        />
        <p className="tiny muted">
          Public trackers can appear in social features. Every AT Protocol record is world-readable either way; “unlisted” is not privacy.
        </p>
      </div>
      {entryCount > 0 && (
        <div className="field">
          <label>Export</label>
          <div className="row wrap" style={{ gap: 8 }}>
            <button className="chip chip-ghost" onClick={() => doExport('csv')}>
              <Download size={13} /> CSV
            </button>
            <button className="chip chip-ghost" onClick={() => doExport('json')}>
              <Download size={13} /> JSON
            </button>
          </div>
          <p className="tiny muted" style={{ marginTop: 4 }}>
            Download this tracker’s {entryCount} logged {entryCount === 1 ? 'entry' : 'entries'}. Your data already lives in
            your own PDS — this is just a local copy.
          </p>
        </div>
      )}
      <div className="row wrap" style={{ gap: 8 }}>
        <button className="btn" onClick={() => toggleArchive(tracker)}>
          <Archive size={16} /> {archived ? 'Unarchive' : 'Archive'}
        </button>
        <button className="btn" onClick={doCopy}>
          <Copy size={16} /> Duplicate
        </button>
        {!confirm ? (
          <button className="btn danger-text" style={{ marginLeft: 'auto' }} onClick={() => setConfirm(true)}>
            <Trash2 size={16} /> Delete
          </button>
        ) : (
          <button
            className="btn btn-danger"
            style={{ marginLeft: 'auto' }}
            onClick={async () => {
              await deleteTracker(tracker)
              onClose()
            }}
          >
            Delete{entryCount > 0 ? ` + ${entryCount} ${entryCount === 1 ? 'log' : 'logs'}` : ''}
          </button>
        )}
      </div>
    </div>
  )
}
