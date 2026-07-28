import { useState, useEffect, useMemo } from 'react'
import {
  Plus,
  Trash2,
  Archive,
  ArchiveRestore,
  FolderPlus,
  Copy,
  Zap,
  Pencil,
  Download,
  ArrowLeft,
  Trophy,
  History,
} from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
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
import { GoalStatus, StatRows, dayStates, barsFor } from './NumberDetail.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Section from './grain/Section.jsx'
import Glyph from './grain/Glyph.jsx'
import Banner from './grain/Banner.jsx'
import Bars from './grain/Bars.jsx'
import DayDots from './grain/DayDots.jsx'
import Strata from './grain/Strata.jsx'
import ScrubRow from './grain/ScrubRow.jsx'
import Comb from './grain/Comb.jsx'
import Toggle from './grain/Toggle.jsx'
import SpecList from './grain/SpecList.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { TextField } from './grain/Field.jsx'
import {
  SUBSTRATE_META,
  INPUT_METHOD_META,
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
  logNumber,
  editDay,
  clearDay,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { localKey, withinRange, dailyItemCounts } from '../utils/analytics.js'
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
import { fromStored, toStored } from '../utils/scale.js'
import { formatNum, formatReading, dayLabel } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import {
  openFolder,
  openDetail,
  openHistory,
  openLogComposer,
  openFormComposer,
  openScorecard,
} from '../state/uiStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { useWakeLock } from '../hooks/useWakeLock.js'
import SheetScreenControls from './SheetScreenControls.jsx'
import { pushToast } from '../state/toastStore.js'

// The tracker detail sheet in GRAIN. Two screens behind one sheet: the DATA view
// (the live reading as a 2-unit row, the strata under it rewinding it to a past
// day, the trend, the stat rows, the calendar) and the SETTINGS view, reached by
// the "Full spec" link — because rule 5 says nothing about a tracker is gated:
// the settings screen opens with the tracker's complete SpecList.

const round2 = (n) => Math.round(n * 100) / 100

const RANGE_DAYS = { week: 7, month: 30, year: 365 }
const RANGE_OPTIONS = [
  { value: 'week', label: 'Week', short: '7d' },
  { value: 'month', label: 'Month', short: '30d' },
  { value: 'year', label: 'Year', short: '1y' },
]

// How many periods the strata scrub exposes. Older days keep their own screen
// (HistorySheet), which the calendar section still links to.
const STRATA_DAYS = 14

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
    <div className="g-inline">
      <input
        className="g-input g-grow"
        placeholder="Add a milestone"
        value={msInput}
        onChange={(e) => setMsInput(e.target.value)}
        onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), add())}
        maxLength={200}
        aria-label="Add a milestone"
      />
      <Btn
        variant="primary"
        iconOnly
        icon={<Plus size={18} />}
        ariaLabel="Add milestone"
        onClick={add}
        disabled={!msInput.trim()}
      />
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

// The last N local days as strata items, oldest → newest (today is the right-most
// bar, which is what the primitive expects).
function strataDays(byDate, n) {
  const out = []
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date()
    d.setDate(d.getDate() - i)
    const key = localKey(d)
    out.push({ key, label: dayLabel(key), filled: (byDate[key] || 0) > 0 })
  }
  return out
}

// The Number data view: THE ROW IS THE CONTROL. The live reading is one 2-unit
// row (scrub / comb / toggle by input method); the strata under it rewind that
// row to a past day, editable in place — which is what replaces the old
// per-day round-trip for the recent window.
function NumberData({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const method = inputMethodOf(tracker) || 'value'
  const [range, setRange] = useState('month')
  const [sel, setSel] = useState(STRATA_DAYS - 1)
  useEffect(() => {
    setRange('month')
    setSel(STRATA_DAYS - 1)
  }, [tracker.uri])

  const status = deriveGoalStatus(tracker, entries)
  const goal = v.goal
  // Connected trackers are auto-tracked (the store refuses manual writes) and
  // archived trackers are retired — the reading row goes read-only for both.
  const readOnly = hasConnection(tracker) || !!v.archivedAt

  const byDate = useMemo(() => valuesByDate(entries), [entries])
  const strata = useMemo(() => strataDays(byDate, STRATA_DAYS), [byDate])
  const day = strata[Math.min(sel, strata.length - 1)] || strata[strata.length - 1]
  const dayValue = day ? byDate[day.key] ?? 0 : 0
  const logged = day ? byDate[day.key] !== undefined : false

  const commit = async (next) => {
    if (!day || readOnly) return
    // An existing datapoint is EDITED in place (keeps createdAt/backfill); a day
    // with nothing on it is a fresh log through the deterministic per-day rkey.
    if (logged) await editDay(tracker, day.key, next)
    else await logNumber(tracker, next, { date: day.key })
  }
  const clear = async () => {
    if (!day || readOnly) return
    await clearDay(tracker, day.key)
  }

  // Reach reference line only for per-reading targets — a cumulative (sum)
  // target lives on another axis and would flatten the daily series.
  const goalRef =
    status.type === 'reach' && (goal?.aggregation || 'latest') !== 'sum' && Number.isFinite(status.target)
      ? status.target
      : null
  const targetScaled = goalRef != null ? toStored(goalRef, scale) : null

  // Scrub bounds: the tracker's own guardrails when set, else a range wide
  // enough to hold the target and everything ever logged.
  const cfg = v.entry || {}
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  const max = Number.isFinite(cfg.max)
    ? cfg.max
    : Math.max(
        toStored(10, scale),
        Math.ceil((allTimeMaxScaled(entries) || 0) * 1.25),
        targetScaled != null ? Math.ceil(targetScaled * 1.25) : 0,
      )
  const step = Number.isFinite(cfg.step) && cfg.step > 0 ? cfg.step : Math.max(1, Math.round(toStored(1, scale) / 10))
  // The reading, its target notch and the goal denominator all speak through
  // this one formatter — full precision + unit, never compacted.
  const fmt = (x) => formatReading(round2(fromStored(x, scale)), v.unit)
  const parse = (s) => {
    const n = parseFloat(String(s).replace(/[^0-9.eE+-]/g, ''))
    return Number.isFinite(n) ? toStored(n, scale) : null
  }

  const bars = useMemo(() => barsFor(entries, { rangeDays: RANGE_DAYS[range] || 30, scale }), [entries, range, scale])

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
  // Streak goals count met PERIODS (a weekly habit's number is weeks, not days)
  // — label with the goal's own cadence unit.
  const metUnit = goal?.type === 'streak' ? PERIOD_LABEL[period] || 'day' : 'day'
  const fourth =
    daysMet != null
      ? { val: daysMet, label: daysMet === 1 ? `${metUnit} met` : `${metUnit}s met`, tone: 'accent' }
      : ['counter', 'toggle'].includes(method)
        ? { val: formatReading(round2(totalReal), v.unit), label: 'total' }
        : { val: entries.length, label: entries.length === 1 ? 'entry' : 'entries' }

  const ratingMax = Number.isFinite(v.rating?.max) ? v.rating.max : 5
  const ratingMin = Number.isFinite(v.rating?.min) ? v.rating.min : 1
  const ratingWords = ['', ...(v.rating?.labels || [])]

  let liveRow = null
  if (day) {
    const label = day.label
    const sub = logged ? fmt(dayValue) : 'Not logged'
    if (method === 'toggle') {
      liveRow = (
        <Toggle
          label={label}
          sub={logged ? undefined : 'Not logged'}
          checked={dayValue >= 1}
          disabled={readOnly}
          onLabel="Done"
          offLabel="Not yet"
          onChange={(next) => commit(next ? 1 : 0)}
        />
      )
    } else if (method === 'rating') {
      liveRow = (
        <Comb
          label={label}
          teeth={ratingMax}
          min={ratingMin}
          value={logged ? dayValue : 0}
          words={ratingWords}
          disabled={readOnly}
          onCommit={commit}
          ariaLabel={`${tracker.value?.name || 'Rating'}, ${label}`}
        />
      )
    } else {
      liveRow = (
        <ScrubRow
          label={label}
          sub={sub}
          value={dayValue}
          min={min}
          max={max}
          step={step}
          target={targetScaled}
          unit={v.unit}
          format={fmt}
          parse={parse}
          fine={max - min > 400}
          disabled={readOnly}
          onCommit={commit}
          ariaLabel={`${tracker.value?.name || 'Value'}, ${label}`}
        />
      )
    }
  }

  return (
    <>
      {readOnly && (
        <Banner>
          {hasConnection(tracker)
            ? 'Auto-tracked — manual logging is off while connected.'
            : 'Archived — unarchive from the full spec to log again.'}
        </Banner>
      )}
      <GoalStatus status={status} fmt={(x) => formatNum(round2(x))} />

      <Section label="Reading">
        {liveRow}
        <Strata
          items={strata}
          selectedIndex={sel}
          onSelect={(i) => setSel(i)}
          onSelectEnd={(i) => setSel(i)}
          ariaLabel="Pick a day to edit"
        />
        <div className="g-inline g-mt-3">
          <Btn size="sm" variant="quiet" onClick={() => setSel(strata.length - 1)} disabled={sel === strata.length - 1}>
            Today
          </Btn>
          {logged && !readOnly && (
            <Btn size="sm" variant="quiet" onClick={clear}>
              Clear this day
            </Btn>
          )}
        </div>
      </Section>

      <Segmented value={range} onChange={setRange} options={RANGE_OPTIONS} block ariaLabel="Chart range" />
      <Section label="Trend">
        {bars.length > 0 ? (
          <Bars
            data={bars}
            goal={goalRef}
            selectedKey={day?.key}
            onSelect={(key) => {
              const i = strata.findIndex((s) => s.key === key)
              if (i >= 0) setSel(i)
            }}
            axis={[bars[0].label, bars[bars.length - 1].label]}
            ariaLabel="Trend"
          />
        ) : (
          <EmptyState label={entries.length ? 'No logs in this range' : 'No data yet'}>
            {entries.length
              ? 'Try a wider range above.'
              : hasConnection(tracker)
                ? 'Connected. Data appears after the next sync.'
                : v.archivedAt
                  ? 'Nothing was logged.'
                  : 'Drag the reading row above to log your first day.'}
          </EmptyState>
        )}
      </Section>

      <StatRows
        items={[
          { label: `${PERIOD_LABEL[period] || 'day'} streak`, val: streak },
          { label: 'best', val: formatReading(best != null ? round2(best) : null, v.unit) },
          { label: '30-d mean', val: formatReading(mean30 != null ? round2(mean30) : null, v.unit), tone: 'accent' },
          fourth,
        ]}
      />

      <Section
        label="Last 28 days"
        action={
          <Btn size="sm" variant="quiet" icon={<History size={14} />} onClick={() => openHistory(tracker.uri)}>
            History
          </Btn>
        }
      >
        <DayDots days={dayStates(entries, 28)} ariaLabel="Last 28 days" />
        <div className="g-u g-u--top">
          <div className="g-row">
            <span className="g-k">Older days</span>
            <span className="g-v g-v--q">
              {entries.length} {entries.length === 1 ? 'log' : 'logs'}
            </span>
          </div>
        </div>
      </Section>
    </>
  )
}

// The one dim sentence under the tracker's name: the static descriptors first,
// then the LIVE reading (goal status, streak, project progress).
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
    const timeLabelled =
      substrate === 'time' &&
      !goalStatus.indeterminate &&
      (goalStatus.type === 'reach' || (goalStatus.type === 'limit' && goalStatus.target > 0))
        ? `${formatDuration(goalStatus.current)} / ${formatDuration(goalStatus.target)}`
        : null
    status.push(timeLabelled || (!goalStatus.indeterminate && goalStatus.label ? goalStatus.label : goalStatus.type))
  }
  if (goalStatus.type !== 'streak') {
    // Streak goals already carry the streak in their label — don't repeat it.
    const series = substrate === 'number' ? entries : dailyItemCounts(entries)
    const streak = habitStreak(series, habitPeriod(tracker), habitTarget(tracker))
    if (streak > 0) status.push(`streak ${streak}`)
  }
  return { config, status }
}

// SPEC TEXT — the tracker's whole configuration as readable lines (rule 5).
function specItems(tracker, entries) {
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const method = inputMethodOf(tracker)
  const goal = v.goal
  const items = [
    { key: 'name', label: 'name', value: v.name || '—' },
    { key: 'substrate', label: 'substrate', value: SUBSTRATE_META[substrate]?.label || substrate || '—' },
  ]
  if (method) items.push({ key: 'input', label: 'input', value: INPUT_METHOD_META[method]?.label || method })
  if (v.unit) items.push({ key: 'unit', label: 'unit', value: v.unit })
  if (substrate === 'number') items.push({ key: 'scale', label: 'scale', value: String(v.scale || 0) })
  if (v.rating) items.push({ key: 'rating', label: 'rating', value: `${v.rating.min}–${v.rating.max}` })
  if (v.entry && (v.entry.min != null || v.entry.max != null || v.entry.step != null)) {
    items.push({
      key: 'bounds',
      label: 'bounds',
      value: [v.entry.min != null ? `min ${v.entry.min}` : null, v.entry.max != null ? `max ${v.entry.max}` : null, v.entry.step != null ? `step ${v.entry.step}` : null]
        .filter(Boolean)
        .join(' · '),
    })
  }
  items.push({
    key: 'goal',
    label: 'goal',
    value: goal?.type
      ? [goal.type, goal.aggregation, goal.targetValue != null ? `target ${goal.targetValue}` : null, goal.cadence?.frequency]
          .filter(Boolean)
          .join(' · ')
      : 'none (open)',
  })
  if ((v.categories || []).length) items.push({ key: 'categories', label: 'categories', value: v.categories.join(', ') })
  if ((v.vocabulary || []).length) items.push({ key: 'vocabulary', label: 'vocabulary', value: v.vocabulary.join(', ') })
  if ((v.fields || []).length)
    items.push({ key: 'fields', label: 'fields', value: v.fields.map((f) => f.label || f.key).join(', ') })
  if ((v.rollups || []).length)
    items.push({ key: 'rollups', label: 'rollups', value: v.rollups.map((r) => `${r.label || r.key} = ${r.expr}`).join(' · ') })
  if ((v.milestones || []).length) items.push({ key: 'milestones', label: 'milestones', value: String(v.milestones.length) })
  if (hasConnection(tracker))
    items.push({
      key: 'connection',
      label: 'connection',
      value: `${v.connection.collection} · ${v.connection.metric || 'count'}${v.connection.field ? ` · ${v.connection.field}` : ''}`,
    })
  items.push({ key: 'visibility', label: 'visibility', value: v.visibility === 'public' ? 'public' : 'unlisted' })
  if (v.engagement) items.push({ key: 'engagement', label: 'engagement', value: v.engagement })
  if (v.share?.enabled)
    items.push({ key: 'share', label: 'auto-share', value: `${v.share.trigger || 'cadence'}${v.share.every ? ` · every ${v.share.every}` : ''}` })
  items.push({ key: 'entries', label: 'entries', value: String(entries.length) })
  if (v.createdAt) items.push({ key: 'created', label: 'created', value: v.createdAt.slice(0, 10) })
  if (v.archivedAt) items.push({ key: 'archived', label: 'archived', value: v.archivedAt.slice(0, 10) })
  items.push({ key: 'uri', label: 'at-uri', value: tracker.uri })
  return items
}

export default function TrackerDetailSheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  const [confirm, setConfirm] = useState(false)
  const [view, setView] = useState('data') // 'data' | 'settings' — behind the Full spec link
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
          <Btn variant="primary" block icon={<Pencil size={16} />} onClick={() => openLogComposer(tracker.uri)}>
            Write an entry…
          </Btn>
        )
    } else if (substrate === 'dataset') {
      footer = (
        <Btn variant="primary" block icon={<Plus size={16} />} onClick={() => openFormComposer(tracker.uri)}>
          Add a row…
        </Btn>
      )
    } else if (substrate === 'game') {
      // Resume the in-progress match (no endedAt/result) if one exists, else start.
      const live = entries.find((e) => !e.value?.endedAt && !e.value?.result)
      footer = (
        <Btn
          variant="primary"
          block
          icon={<Trophy size={16} />}
          onClick={() => openScorecard(tracker.uri, live?.rkey || null)}
        >
          {live ? 'Resume match…' : 'Start a match…'}
        </Btn>
      )
    } else if (substrate === 'project') {
      footer = <ProjectFooter tracker={tracker} />
    }
  }

  const cfg = tracker ? configLine(tracker, entries, substrate, method) : { config: [], status: [] }
  const note = [...cfg.config, ...cfg.status].join(' · ')
  const header = tracker ? (
    <span className="g-inline" style={{ minWidth: 0, flexWrap: 'nowrap' }}>
      {view === 'settings' && (
        <Btn
          iconOnly
          size="sm"
          variant="quiet"
          icon={<ArrowLeft size={18} />}
          ariaLabel="Back to tracker"
          onClick={() => setView('data')}
        />
      )}
      {tracker.value?.icon ? <Glyph icon={tracker.value.icon} /> : null}
      <span className="g-grow g-trunc" style={{ minWidth: 0 }}>
        <span className="g-h3 g-trunc" style={{ display: 'block' }}>
          {tracker.value?.name || 'Tracker'}
        </span>
        <span className="g-sub g-trunc" style={{ display: 'block' }}>
          {view === 'settings' ? 'Full spec & settings' : note}
        </span>
      </span>
    </span>
  ) : null

  // "Full spec" is a ROW, not header chrome. As a header action it cost 99px of a
  // 390px head and squeezed the tracker's own name to "Body w…" — and the name is
  // the most important text on the screen. It now sits at the foot of the data
  // view as a full-width row, which is also the more Grain answer: options live in
  // rows, and rule 5 means it is always there rather than gated behind a menu.
  const headerActions = tracker ? <SheetScreenControls /> : null

  const specRow =
    tracker && view === 'data' ? (
      <Group top>
        <Row
          units={2}
          label="Full spec"
          sub="Every option this tracker has"
          value="→"
          onPress={() => setView('settings')}
          ariaLabel="Full spec and settings"
        />
      </Group>
    ) : null

  // Project readings: milestones carry no timestamps, so the fourth number is
  // what's left rather than "most recent".
  let projectStats = null
  if (tracker && substrate === 'project') {
    const ms = tracker.value?.milestones || []
    const done = projectMilestoneStatus(tracker).filter((r) => r.done).length
    const linked = ms.filter((m) => m.trackerUri).length
    projectStats = [
      { label: 'done', val: done, tone: 'accent' },
      { label: 'total', val: ms.length },
      { label: 'linked', val: linked },
      { label: 'to go', val: Math.max(0, ms.length - done) },
    ]
  }
  const listDays = tracker && substrate === 'list' ? new Set(entries.map((e) => e.value?.date)).size : 0

  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={tracker?.value?.name || 'Tracker'}
      header={header}
      headerActions={headerActions}
      footer={view === 'data' ? footer : null}
      scrollResetKey={view}
    >
      {tracker &&
        (view === 'settings' ? (
          <TrackerSettings
            tracker={tracker}
            entries={entries}
            onClose={onClose}
            confirm={confirm}
            setConfirm={setConfirm}
          />
        ) : (
          <div className="g-stack">
            {tracker.value?.description && <p className="g-lede">{tracker.value.description}</p>}
            {tracker.value?.source?.uri && (
              <p className="g-lede">
                Copied from {tracker.value.source.handle ? `@${tracker.value.source.handle}` : 'another user'}
              </p>
            )}
            {hasConnection(tracker) && substrate !== 'number' && (
              <Banner>Auto-tracked from {tracker.value.connection.collection}</Banner>
            )}
            {archivedTracker && substrate !== 'number' && (
              <Banner>Archived — unarchive from the full spec to log again.</Banner>
            )}

            {substrate === 'number' && <NumberData tracker={tracker} entries={entries} />}
            {substrate === 'time' && <TimeDetail tracker={tracker} entries={entries} />}
            {substrate === 'list' && (
              <>
                <StatRows
                  items={[
                    { label: entries.length === 1 ? 'entry' : 'entries', val: entries.length },
                    { label: listDays === 1 ? 'active day' : 'active days', val: listDays },
                  ]}
                />
                <ListDetail tracker={tracker} entries={entries} />
              </>
            )}
            {substrate === 'dataset' && <StructuredDetail tracker={tracker} entries={entries} />}
            {substrate === 'game' && <GameDetail tracker={tracker} entries={entries} />}
            {substrate === 'project' && (
              <>
                <StatRows items={projectStats} />
                <ProjectDetail tracker={tracker} />
              </>
            )}
            {specRow}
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
        pushToast(
          res.changed
            ? `Backfilled ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ' (capped)' : ''}.`
            : 'Already up to date.',
          'success',
        )
      } else {
        pushToast('Backfill failed. Try again.', 'error')
      }
    } finally {
      setBackfilling(false)
    }
  }

  return (
    <Section label="Auto-tracking">
      {connected && !editing && (
        <>
          <Group>
            <Row units={1} label="Collection" value={conn.collection} />
            <Row units={1} label="Metric" value={conn.metric || 'count'} tone="quiet" />
          </Group>
          <div className="g-inline g-mt-3">
            <Btn
              size="sm"
              onClick={() => {
                setDraft({ ...conn })
                setEditing(true)
              }}
            >
              Edit
            </Btn>
            <Btn size="sm" onClick={backfill} disabled={backfilling}>
              {backfilling ? 'Backfilling…' : conn.backfilledAt ? 'Re-backfill' : 'Backfill history'}
            </Btn>
            <Btn size="sm" variant="danger" onClick={remove}>
              Disconnect
            </Btn>
          </div>
          <p className="g-lede g-mt-3">
            New days sync automatically when you open the app. <b>Backfill history</b> is a one-off import of your past{' '}
            {conn.collection.split('.').pop()} records from before you connected; it runs in the background and is
            flagged so it can be kept out of feeds.
            {conn.backfilledAt ? ' Last backfilled recently.' : ''}
          </p>
        </>
      )}
      {!connected && !editing && (
        <Chip
          ghost
          icon={<Zap size={13} />}
          onClick={() => {
            setDraft({ metric: 'count', dateField: 'createdAt' })
            setEditing(true)
          }}
        >
          Connect a lexicon
        </Chip>
      )}
      {editing && (
        <div className="g-stack">
          <ConnectionForm value={draft} onChange={setDraft} scale={scale} />
          <div className="g-inline">
            <Btn className="g-grow" onClick={() => setEditing(false)} disabled={saving}>
              Cancel
            </Btn>
            <Btn variant="primary" className="g-grow" onClick={save} disabled={saving || !draft?.collection}>
              {saving ? 'Connecting…' : 'Connect'}
            </Btn>
          </div>
        </div>
      )}
      <p className="g-lede g-mt-3">
        Auto-tracked trackers pull their data from another record type in your PDS; manual logging is turned off while
        connected.
      </p>
    </Section>
  )
}

// Editable icon + name + description — the create sheet sets them, this keeps
// them editable afterwards (dirty → Save). Tapping the emoji tile opens the
// picker and the change saves immediately.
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
  return (
    <Section label="Details">
      <div className="g-stack">
        <div className="g-inline">
          <EmojiPicker
            value={v.icon || ''}
            onChange={(val) => updateTracker(tracker, { icon: val || undefined })}
            kind={substrate}
            variant="glyph"
          />
          <input
            className="g-input g-grow"
            value={name}
            onChange={(e) => {
              setName(e.target.value)
              setDirty(true)
            }}
            maxLength={100}
            aria-label="Name"
            placeholder="Name"
          />
        </div>
        <TextField
          label="Description"
          value={desc}
          onChange={(next) => {
            setDesc(next)
            setDirty(true)
          }}
          multiline
          rows={3}
          maxLength={1000}
          placeholder="What is this tracking, and why?"
        />
        {dirty && (
          <Btn variant="primary" onClick={save} disabled={!name.trim()}>
            Save details
          </Btn>
        )}
      </div>
    </Section>
  )
}

export function TrackerSettings({ tracker, entries, onClose, confirm, setConfirm }) {
  const { folders, preferences, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const substrate = substrateOf(tracker)
  const connectable = isConnectable(tracker)
  const list = entriesByTracker[tracker.uri] || entries || []
  const entryCount = list.length
  const qlMode = quickLogModeFor(normalizeQuickLog(preferences?.value?.quickLog), tracker.uri)
  const noPresets = substrate === 'number' && !(v.presets && v.presets.length)
  const doCopy = async () => {
    const t = await copyTracker(substrate, v)
    pushToast('Copied to a new tracker', 'success')
    onClose()
    openDetail(t.uri)
  }
  const doExport = (format) => {
    if (format === 'csv') exportTrackerCsv(tracker, list)
    else exportTrackerJson(tracker, list)
    pushToast('Export downloaded', 'success')
  }
  return (
    <div className="g-stack">
      {/* Rule 5: nothing about a tracker is gated — the spec opens the screen. */}
      <Section label="Spec">
        <SpecList items={specItems(tracker, list)} onCopy={() => pushToast('Spec copied', 'success')} />
      </Section>

      <DetailsSettings tracker={tracker} substrate={substrate} />
      <GoalSettings tracker={tracker} />

      {substrate !== 'project' && (
        <Section label="Quick Log">
          <Segmented
            value={qlMode}
            onChange={(val) => setQuickLogMode(tracker.uri, val)}
            block
            ariaLabel="Quick Log mode"
            options={[
              { value: 'off', label: 'Off' },
              { value: 'full', label: 'Full' },
              { value: 'square', label: 'Square' },
            ]}
          />
          <p className="g-lede g-mt-3">
            Whether this tracker appears in the Quick Log sheet. <b>Full</b> shows status and inputs; <b>Square</b> is a
            one-tap button.
            {qlMode === 'square' && noPresets
              ? ' Add a quick-log preset below so a square button can log an amount in one tap.'
              : ''}{' '}
            Reorder and group buttons from the Quick Log sheet’s Customize menu.
          </p>
        </Section>
      )}

      {substrate === 'number' && !hasConnection(tracker) && <NumberConfigSettings tracker={tracker} />}
      {substrate === 'time' && <TimeConfigSettings tracker={tracker} />}
      {substrate === 'list' && <ListConfigSettings tracker={tracker} />}
      {substrate === 'dataset' && <StructuredSchemaSettings tracker={tracker} />}
      {connectable && <ConnectionSettings tracker={tracker} />}
      <EngagementSettings tracker={tracker} />
      <ShareSettings tracker={tracker} />

      <Section label="Folders">
        <ChipStrip>
          {folders.map((f) => {
            const on = (f.value?.members || []).includes(tracker.uri)
            return (
              <Chip key={f.uri} selected={on} onClick={() => toggleFolderMember(f, tracker.uri)}>
                {f.value?.name || 'Folder'}
              </Chip>
            )
          })}
          <Chip ghost icon={<FolderPlus size={13} />} onClick={() => openFolder(null)}>
            New
          </Chip>
        </ChipStrip>
      </Section>

      <Section label="Visibility">
        <Segmented
          value={v.visibility === 'public' ? 'public' : 'unlisted'}
          onChange={(val) => setVisibility(tracker, val)}
          block
          ariaLabel="Visibility"
          options={[
            { value: 'unlisted', label: 'Unlisted' },
            { value: 'public', label: 'Public' },
          ]}
        />
        <p className="g-lede g-mt-3">
          Public trackers can appear in social features. Every AT Protocol record is world-readable either way;
          “unlisted” is not privacy.
        </p>
      </Section>

      {entryCount > 0 && (
        <Section label="Export">
          <div className="g-inline">
            <Btn size="sm" icon={<Download size={14} />} onClick={() => doExport('csv')}>
              CSV
            </Btn>
            <Btn size="sm" icon={<Download size={14} />} onClick={() => doExport('json')}>
              JSON
            </Btn>
          </div>
          <p className="g-lede g-mt-3">
            Download this tracker’s {entryCount} logged {entryCount === 1 ? 'entry' : 'entries'}. Your data already lives
            in your own PDS — this is just a local copy.
          </p>
        </Section>
      )}

      <Section label="Manage">
        <Group>
          <Row
            units={2}
            label={archived ? 'Unarchive' : 'Archive'}
            sub={archived ? 'Bring it back and log again' : 'Retire it without deleting anything'}
            icon={archived ? <ArchiveRestore size={16} /> : <Archive size={16} />}
            onPress={() => toggleArchive(tracker)}
          />
          <Row
            units={2}
            label="Duplicate"
            sub="A fresh tracker with the same configuration"
            icon={<Copy size={16} />}
            onPress={doCopy}
          />
        </Group>
        {!confirm ? (
          <Btn variant="quiet" block className="g-mt-3" icon={<Trash2 size={16} />} onClick={() => setConfirm(true)}>
            Delete tracker
          </Btn>
        ) : (
          <Btn
            variant="danger"
            block
            className="g-mt-3"
            icon={<Trash2 size={16} />}
            onClick={async () => {
              await deleteTracker(tracker)
              onClose()
            }}
          >
            Delete{entryCount > 0 ? ` + ${entryCount} ${entryCount === 1 ? 'log' : 'logs'}` : ''}
          </Btn>
        )}
      </Section>
    </div>
  )
}
