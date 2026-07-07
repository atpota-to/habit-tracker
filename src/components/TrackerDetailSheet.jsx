import { useState, useEffect, useMemo } from 'react'
import {
  Check,
  Plus,
  Trash2,
  Archive,
  ArchiveRestore,
  FolderPlus,
  Copy,
  Zap,
  Pencil,
  Download,
  MoreHorizontal,
  ArrowLeft,
  Trophy,
} from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import Ticker from './Ticker.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import GoalSettings from './GoalSettings.jsx'
import NumberConfigSettings from './NumberConfigSettings.jsx'
import ListConfigSettings from './ListConfigSettings.jsx'
import StructuredSchemaSettings from './StructuredSchemaSettings.jsx'
import TimeConfigSettings from './TimeConfigSettings.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import ListDetail from './ListDetail.jsx'
import StructuredDetail from './StructuredDetail.jsx'
import TimeDetail from './TimeDetail.jsx'
import GameDetail from './GameDetail.jsx'
import ProjectDetail from './ProjectDetail.jsx'
import NumberEntryBar from './NumberEntryBar.jsx'
import ChoiceBar from './ChoiceBar.jsx'
import ClockBar from './ClockBar.jsx'
import ShareSettings from './ShareSettings.jsx'
import EngagementSettings from './EngagementSettings.jsx'
import LineChart from './charts/LineChart.jsx'
import CalendarHeatmap from './charts/CalendarHeatmap.jsx'
import TickRuler from './instruments/TickRuler.jsx'
import {
  SUBSTRATE_META,
  INPUT_METHOD_META,
  substrateStyle,
  substrateOf,
  inputMethodOf,
  isConnectable,
} from '../constants/kinds.js'
import {
  useTrackers,
  addMilestone,
  setVisibility,
  toggleArchive,
  deleteTracker,
  updateTracker,
  copyTracker,
  toggleFolderMember,
  setQuickLogMode,
  connectTracker,
  disconnectTracker,
  backfillConnectedTracker,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { series as analyticsSeries, calendarCells, withinRange, dailyItemCounts } from '../utils/analytics.js'
import {
  habitStreak,
  habitPeriod,
  habitTarget,
  successCount,
  meanScaled,
  allTimeMaxScaled,
  valuesByDate,
  PERIOD_LABEL,
} from '../utils/metrics.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { openFolder, openDetail, openHistory, openLogComposer, openFormComposer, openScorecard } from '../state/uiStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { useWakeLock } from '../hooks/useWakeLock.js'
import SheetScreenControls from './SheetScreenControls.jsx'
import { pushToast } from '../state/toastStore.js'

// The tracker detail sheet is chart-first (Observatory phase 2): a 'data' view
// (glance header → hero chart → stat quartet → calendar → the sticky log bar)
// with every settings section behind the header's ⋯ toggle. The shared
// per-substrate bodies (ListDetail / StructuredDetail / ProjectDetail) are also
// consumed by RecordView, so they stay untouched; the Number data view is
// composed locally here from the shared chart components + pure metric utils.

const round2 = (n) => Math.round(n * 100) / 100

const RANGE_DAYS = { week: 7, month: 30, year: 365 }
const RANGE_OPTIONS = [
  { value: 'week', label: 'Week' },
  { value: 'month', label: 'Month' },
  { value: 'year', label: 'Year' },
]

// Footer for a Project: a quick "add a milestone" input (full builder lives in
// GoalSettings → ProjectMilestoneSettings).
function ProjectFooter({ tracker }) {
  const [msInput, setMsInput] = useState('')
  useEffect(() => setMsInput(''), [tracker.uri])
  const add = () => {
    const t = msInput.trim()
    if (!t) return
    addMilestone(tracker, t)
    setMsInput('')
  }
  return (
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
}

// One glass stat tile — a reading over a mono label (contract recipes).
function QuartetTile({ val, label }) {
  return (
    <div className="dq-tile">
      <div className="dq-val tnum">{val}</div>
      <div className="dq-label">{label}</div>
    </div>
  )
}

// Days on which the goal condition held, from the per-day value map. Streak
// goals count met periods; reach(latest/mean)/range/limit compare each day's
// stored value against the goal's scaled bounds (entries and goal targets share
// the tracker scale). Returns null when a per-day "met" is undefined (no goal,
// or a cumulative sum target) so the caller can fall back to TOTAL/ENTRIES.
function daysMeetingGoal(tracker, entries, goal) {
  if (!goal || goal.type == null) return null
  if (goal.type === 'streak') {
    return successCount(entries, habitPeriod(tracker), habitTarget(tracker))
  }
  const byDate = valuesByDate(entries)
  const dates = Object.keys(byDate)
  const t = Number(goal.targetValue)
  if (goal.type === 'reach') {
    if ((goal.aggregation || 'latest') === 'sum') return null // cumulative target — no per-day met
    if (!Number.isFinite(t)) return null
    const inc = (goal.direction || 'increase') === 'increase'
    return dates.filter((d) => (inc ? byDate[d] >= t : byDate[d] <= t)).length
  }
  if (goal.type === 'range') {
    const min = goal.min != null ? Number(goal.min) : null
    const max = goal.max != null ? Number(goal.max) : null
    if (min == null && max == null) return null
    return dates.filter((d) => (min == null || byDate[d] >= min) && (max == null || byDate[d] <= max)).length
  }
  if (goal.type === 'limit') {
    if (!Number.isFinite(t)) return null
    // A per-day comparison is only truthful for a DAILY cap. A weekly/monthly
    // limit budgets the whole window (deriveLimit uses periodProgress), so
    // comparing single days against the window cap would mark every day of a
    // blown week as "met" — fall back to TOTAL/ENTRIES instead.
    if ((goal.cadence?.frequency || 'daily') !== 'daily') return null
    return dates.filter((d) => byDate[d] <= t).length
  }
  return null
}

// The Number data view: range segmented → hero chart (goal gauge + reference
// line) → 2×2 stat quartet → tappable month calendar. All derivations are pure
// and defensive: empty entries render zeros / an empty-state, never NaN.
function NumberData({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const method = inputMethodOf(tracker) || 'value'
  const [range, setRange] = useState('month')
  useEffect(() => setRange('month'), [tracker.uri])

  const status = deriveGoalStatus(tracker, entries)
  const goal = v.goal

  const points = useMemo(
    () => analyticsSeries(entries, { rangeDays: RANGE_DAYS[range] || 30, scale }),
    [entries, range, scale],
  )
  const cells = useMemo(() => calendarCells(entries, { weeks: 5, scale }), [entries, scale])

  // Reach reference line only for per-reading targets — a cumulative (sum)
  // target lives on another axis and would flatten the daily series.
  const goalRef =
    status.type === 'reach' && (goal?.aggregation || 'latest') !== 'sum' && Number.isFinite(status.target)
      ? status.target
      : null

  const period = habitPeriod(tracker)
  const streak = habitStreak(entries, period, habitTarget(tracker))
  const best = entries.length ? fromStored(allTimeMaxScaled(entries), scale) : null
  const last30 = withinRange(entries, 30)
  const mean30 = last30.length ? fromStored(meanScaled(last30), scale) : null
  const daysMet = daysMeetingGoal(tracker, entries, goal)
  const totalReal = fromStored(
    (entries || []).reduce((s, e) => s + (Number(e.value?.value) || 0), 0),
    scale,
  )
  // Streak goals count met PERIODS (a weekly habit's number is weeks, not
  // days) — label with the goal's own cadence unit.
  const metUnit = goal?.type === 'streak' ? PERIOD_LABEL[period] || 'day' : 'day'
  const fourth =
    daysMet != null
      ? { val: daysMet, label: daysMet === 1 ? `${metUnit} met` : `${metUnit}s met` }
      : ['counter', 'toggle'].includes(method)
        ? { val: formatNum(round2(totalReal)), label: v.unit ? `${v.unit} total` : 'total' }
        : { val: entries.length, label: entries.length === 1 ? 'entry' : 'entries' }

  const pct = status.progress != null ? Math.round(status.progress * 100) : 0

  return (
    <>
      <Segmented value={range} onChange={setRange} options={RANGE_OPTIONS} />
      <div className="dhero">
        {status.type !== 'none' && (
          <div className="dhero-goal">
            <div className="dhero-goal-row">
              <span className="dhero-goal-k">
                {status.indeterminate ? 'Goal · waiting for data' : status.met ? 'Goal · met' : 'Goal'}
              </span>
              {!status.indeterminate && status.label ? <span className="dhero-goal-v">{status.label}</span> : null}
            </div>
            <TickRuler
              percent={status.indeterminate ? 0 : pct}
              target={status.target != null || status.max != null ? 100 : null}
            />
          </div>
        )}
        {points.length > 0 ? (
          <LineChart points={points} area goal={goalRef} height={180} />
        ) : (
          <div className="dempty">
            <div className="dempty-k">{entries.length ? 'No logs in this range' : 'No data yet'}</div>
            <div className="dempty-s">
              {entries.length
                ? 'Try a wider range above.'
                : hasConnection(tracker)
                  ? 'Connected. Data appears after the next sync.'
                  : v.archivedAt
                    ? 'Nothing was logged.'
                    : 'Log your first entry from the bar below.'}
            </div>
          </div>
        )}
      </div>
      <div className="dquartet">
        <QuartetTile val={streak} label={`${PERIOD_LABEL[period] || 'day'} streak`} />
        <QuartetTile val={best != null ? formatNum(round2(best)) : '—'} label="best" />
        <QuartetTile val={mean30 != null ? formatNum(round2(mean30)) : '—'} label="30-d mean" />
        <QuartetTile val={fourth.val} label={fourth.label} />
      </div>
      <div>
        {/* One tap target for the whole calendar — per-day editing (incl. logging
            a past day) lives in HistorySheet, same destination as before. */}
        <button
          type="button"
          className="dcal-btn"
          onClick={() => openHistory(tracker.uri)}
          aria-label={`Log history, ${entries.length} ${entries.length === 1 ? 'log' : 'logs'}, tap to edit a day`}
        >
          <CalendarHeatmap cells={cells} height={120} />
          <div className="dcal-hint" aria-hidden="true">
            <span>Tap a day to edit</span>
            <span className="tnum">
              {entries.length} {entries.length === 1 ? 'log' : 'logs'}
            </span>
          </div>
        </button>
      </div>
    </>
  )
}

// The mono line under the name, split into two lists: `config` = the static
// descriptors (SUBSTRATE · INPUT · CATEGORIES) which may safely ride the
// overflow ticker, and `status` = the LIVE data (goal reading, streak, project
// progress) which must stay static — it used to scroll past inside the marquee
// (and got clipped entirely under prefers-reduced-motion).
function configLine(tracker, entries, substrate, method) {
  const config = []
  const status = []
  const meta = SUBSTRATE_META[substrate]
  if (meta) config.push(meta.label)
  const mm = method ? INPUT_METHOD_META[method] : null
  if (mm) config.push(mm.label)
  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    if (ms.length) {
      const done = projectMilestoneStatus(tracker).filter((r) => r.done).length
      status.push(`${done}/${ms.length} done`)
    }
    return { config, status }
  }
  if (substrate === 'time') {
    const cats = tracker.value?.categories || []
    if (cats.length) config.push(`${cats.length} ${cats.length === 1 ? 'category' : 'categories'}`)
  }
  const goalStatus = deriveGoalStatus(tracker, entries)
  if (goalStatus.type !== 'none') {
    // A time goal's readings are summed seconds — speak them as durations, not
    // raw numbers (the limit-0 "days clean" label counts days, so it passes).
    const timeLabel =
      substrate === 'time' &&
      !goalStatus.indeterminate &&
      (goalStatus.type === 'reach' || (goalStatus.type === 'limit' && goalStatus.target > 0))
        ? `${formatDuration(goalStatus.current)} / ${formatDuration(goalStatus.target)}`
        : null
    // A resolvable goal reads its live summary; an unresolved one names its type.
    status.push(timeLabel || (!goalStatus.indeterminate && goalStatus.label ? goalStatus.label : goalStatus.type))
  }
  if (goalStatus.type !== 'streak') {
    // Streak goals already carry the streak in their label — don't repeat it.
    const series = substrate === 'number' ? entries : dailyItemCounts(entries)
    const streak = habitStreak(series, habitPeriod(tracker), habitTarget(tracker))
    if (streak > 0) status.push(`streak ${streak}`)
  }
  return { config, status }
}

export default function TrackerDetailSheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  const [confirm, setConfirm] = useState(false)
  const [view, setView] = useState('data') // 'data' | 'settings' — settings live behind the header ⋯
  // Keep the screen awake while this sheet is open and keep-awake (or focus) is on.
  const { keepAwake, focus } = useScreen()
  useWakeLock(open && (keepAwake || focus))
  // Leave focus mode when the sheet closes so chrome comes back for the page.
  useEffect(() => {
    if (!open) exitFocus()
  }, [open])
  useEffect(() => {
    setConfirm(false)
    setView('data')
  }, [uri])

  const substrate = tracker ? substrateOf(tracker) : null
  const method = tracker ? inputMethodOf(tracker) : null
  const archivedTracker = !!tracker?.value?.archivedAt

  // ---- thumb-first bottom action bar (primary data entry) ----
  // Connected trackers are auto-tracked (read-only) and archived trackers are
  // retired (the store refuses their writes too) — no manual entry bar. The bar
  // belongs to the data view; the settings view keeps the footer clear.
  let footer = null
  if (tracker && !hasConnection(tracker) && !archivedTracker) {
    if (substrate === 'number') {
      footer = <NumberEntryBar tracker={tracker} entries={entries} />
    } else if (substrate === 'time') {
      footer = <ClockBar tracker={tracker} />
    } else if (substrate === 'list') {
      footer =
        method === 'choice' ? (
          <ChoiceBar tracker={tracker} />
        ) : (
          <button type="button" className="lb-compose-trigger grow" onClick={() => openLogComposer(tracker.uri)}>
            <Pencil size={16} />
            <span className="grow" style={{ textAlign: 'left' }}>
              Write an entry…
            </span>
          </button>
        )
    } else if (substrate === 'dataset') {
      footer = (
        <button type="button" className="lb-compose-trigger grow" onClick={() => openFormComposer(tracker.uri)}>
          <Plus size={16} />
          <span className="grow" style={{ textAlign: 'left' }}>
            Add a row…
          </span>
        </button>
      )
    } else if (substrate === 'game') {
      // Resume the in-progress match (no endedAt/result) if one exists, else start.
      const live = entries.find((e) => !e.value?.endedAt && !e.value?.result)
      footer = (
        <button type="button" className="lb-compose-trigger grow" onClick={() => openScorecard(tracker.uri, live?.rkey || null)}>
          <Trophy size={16} />
          <span className="grow" style={{ textAlign: 'left' }}>
            {live ? 'Resume match…' : 'Start a match…'}
          </span>
        </button>
      )
    } else if (substrate === 'project') {
      footer = <ProjectFooter tracker={tracker} />
    }
  }

  // Compressed one-row header: glyph orb + name + a mono config line, with the
  // view toggle (⋯ into settings, back arrow out) beside the Sheet's close.
  const cfg = tracker ? configLine(tracker, entries, substrate, method) : { config: [], status: [] }
  const header = tracker ? (
    <div className="detail-head" style={substrateStyle(substrate)}>
      {view === 'settings' && (
        <button className="btn btn-icon btn-ghost" onClick={() => setView('data')} aria-label="Back to tracker">
          <ArrowLeft size={18} />
        </button>
      )}
      <div className="tcard-icon">
        <TrackerGlyph icon={tracker.value?.icon} substrate={substrate} size={20} />
      </div>
      <div className="grow detail-head-text">
        <div className="detail-head-name">{tracker.value?.name || 'Tracker'}</div>
        <div className="detail-head-kind">
          {view === 'settings' ? (
            <Ticker className="detail-head-cfg" text="Settings" />
          ) : (
            <>
              <Ticker className="detail-head-cfg" text={cfg.config.join(' · ')} />
              {cfg.status.length > 0 && <span className="detail-head-status">{cfg.status.join(' · ')}</span>}
            </>
          )}
        </div>
      </div>
      {view === 'data' && (
        <button className="btn btn-icon btn-ghost" onClick={() => setView('settings')} aria-label="Tracker settings">
          <MoreHorizontal size={18} />
        </button>
      )}
    </div>
  ) : null

  // Slim status notes that sit under the header — only rendered when present.
  const hasNotes =
    !!tracker &&
    (!!tracker.value?.description || !!tracker.value?.source?.uri || hasConnection(tracker) || archivedTracker)

  // Project quartet: milestones carry no timestamps, so the fourth reading is
  // what's left rather than "most recent".
  let projectQuartet = null
  if (tracker && substrate === 'project') {
    const ms = tracker.value?.milestones || []
    const done = projectMilestoneStatus(tracker).filter((r) => r.done).length
    const linked = ms.filter((m) => m.trackerUri).length
    projectQuartet = { done, total: ms.length, linked, left: Math.max(0, ms.length - done) }
  }
  const listDays = tracker && substrate === 'list' ? new Set(entries.map((e) => e.value?.date)).size : 0

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={tracker?.value?.name || 'Tracker'}
      header={header}
      headerActions={tracker ? <SheetScreenControls /> : null}
      footer={view === 'data' ? footer : null}
    >
      {tracker &&
        (view === 'settings' ? (
          <div className="stack gap-16" style={substrateStyle(substrate)}>
            <TrackerSettings tracker={tracker} onClose={onClose} confirm={confirm} setConfirm={setConfirm} />
          </div>
        ) : (
          <div className={`stack gap-16 ddata ddata-${substrate}`} style={substrateStyle(substrate)}>
            {hasNotes && (
              <div className="stack" style={{ gap: 4 }}>
                {tracker.value?.description && <div className="small secondary">{tracker.value.description}</div>}
                {tracker.value?.source?.uri && (
                  <div className="tiny muted">
                    Copied from {tracker.value.source.handle ? `@${tracker.value.source.handle}` : 'another user'}
                  </div>
                )}
                {hasConnection(tracker) && (
                  <div className="conn-tag">
                    <Zap size={12} /> Auto-tracked from {tracker.value.connection.collection}
                  </div>
                )}
                {archivedTracker && (
                  <div className="tiny muted">
                    <Archive size={11} style={{ verticalAlign: -1, marginRight: 4 }} />
                    Archived — unarchive from settings to log again.
                  </div>
                )}
              </div>
            )}

            {substrate === 'number' && <NumberData tracker={tracker} entries={entries} />}
            {/* TimeDetail brings its own goal status + stat row — mounted bare,
                like StructuredDetail. */}
            {substrate === 'time' && <TimeDetail tracker={tracker} entries={entries} />}
            {substrate === 'list' && (
              <>
                {/* 2-up quartet; ListDetail's own stat row is hidden here (44-detail.css)
                    so the timeline stays the primary body without a double stat band. */}
                <div className="dquartet two">
                  <QuartetTile val={entries.length} label={entries.length === 1 ? 'entry' : 'entries'} />
                  <QuartetTile val={listDays} label={listDays === 1 ? 'active day' : 'active days'} />
                </div>
                <ListDetail tracker={tracker} entries={entries} />
              </>
            )}
            {substrate === 'dataset' && <StructuredDetail tracker={tracker} entries={entries} />}
            {substrate === 'game' && <GameDetail tracker={tracker} entries={entries} />}
            {substrate === 'project' && (
              <>
                <div className="dquartet">
                  <QuartetTile val={projectQuartet.done} label="done" />
                  <QuartetTile val={projectQuartet.total} label="total" />
                  <QuartetTile val={projectQuartet.linked} label="linked" />
                  <QuartetTile val={projectQuartet.left} label="to go" />
                </div>
                <ProjectDetail tracker={tracker} />
              </>
            )}
          </div>
        ))}
    </Sheet>
  )
}

// Connect / edit / disconnect an auto-tracking source for a Number tracker.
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
      pushToast('Connected. Auto-tracking on.', 'success')
    } finally {
      setSaving(false)
    }
  }
  const remove = async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected. Your logged data stays.', 'success')
  }
  const backfill = async () => {
    setBackfilling(true)
    try {
      const res = await backfillConnectedTracker(tracker)
      if (res?.ok) {
        pushToast(res.changed ? `Backfilled ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ' (capped)' : ''}.` : 'Already up to date.', 'success')
      } else {
        pushToast('Backfill failed. Try again.', 'error')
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
            {conn.collection.split('.').pop()} records from before you connected; it runs in the background and is flagged so it can be kept out of feeds.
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

// Editable icon + name + description — the create sheet sets them, this keeps them
// editable afterwards (dirty → Save). The emoji tile sits inline with the name so
// the icon and name share one compact row; tapping the tile opens the picker and
// the change saves immediately (name/description commit via the dirty Save button).
function DetailsSettings({ tracker, substrate }) {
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
        <div className="icon-name-row">
          <EmojiPicker
            value={v.icon || ''}
            onChange={(val) => updateTracker(tracker, { icon: val || undefined })}
            kind={substrate}
            variant="glyph"
          />
          <input className="input grow" value={name} onChange={(e) => touch(setName)(e.target.value)} maxLength={100} aria-label="Name" />
        </div>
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

export function TrackerSettings({ tracker, onClose, confirm, setConfirm }) {
  const { folders, preferences, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const substrate = substrateOf(tracker)
  const connectable = isConnectable(tracker)
  const entryCount = (entriesByTracker[tracker.uri] || []).length
  const qlMode = quickLogModeFor(normalizeQuickLog(preferences?.value?.quickLog), tracker.uri)
  const noPresets = substrate === 'number' && !(v.presets && v.presets.length)
  const doCopy = async () => {
    const t = await copyTracker(substrate, v)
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
      <div className="sec-label">Settings</div>
      <DetailsSettings tracker={tracker} substrate={substrate} />
      <GoalSettings tracker={tracker} />
      {substrate !== 'project' && (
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
            {qlMode === 'square' && noPresets ? ' Add a quick-log preset below so a square button can log an amount in one tap.' : ''}{' '}
            Reorder and group buttons from the Quick Log sheet’s Customize menu.
          </p>
        </div>
      )}
      {substrate === 'number' && !hasConnection(tracker) && <NumberConfigSettings tracker={tracker} />}
      {substrate === 'time' && <TimeConfigSettings tracker={tracker} />}
      {substrate === 'list' && <ListConfigSettings tracker={tracker} />}
      {substrate === 'dataset' && <StructuredSchemaSettings tracker={tracker} />}
      {connectable && <ConnectionSettings tracker={tracker} />}
      <EngagementSettings tracker={tracker} />
      <ShareSettings tracker={tracker} />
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
                  <TrackerGlyph icon={f.value?.icon} substrate="project" size={13} />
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
        {/* Icon-only so the whole action row (Archive · Duplicate · Delete) fits
            on one line — the fuller "Delete + N logs" confirm label used to push
            the row to wrap. Label rides the title/aria-label. */}
        <button
          className="btn btn-icon"
          onClick={() => toggleArchive(tracker)}
          title={archived ? 'Unarchive' : 'Archive'}
          aria-label={archived ? 'Unarchive' : 'Archive'}
        >
          {archived ? <ArchiveRestore size={16} /> : <Archive size={16} />}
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
