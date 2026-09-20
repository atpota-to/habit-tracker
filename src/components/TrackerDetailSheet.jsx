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
import GameDetail, { liveMatchRkey } from './GameDetail.jsx'
import ProjectDetail from './ProjectDetail.jsx'
import NumberEntryBar from './NumberEntryBar.jsx'
import ChoiceBar from './ChoiceBar.jsx'
import ClockBar from './ClockBar.jsx'
import ShareSettings from './ShareSettings.jsx'
import EngagementSettings from './EngagementSettings.jsx'
import { GoalStatus, StatRows, dayStates, barsFor, hasReading, emptyDayValue, RANGE_LABEL, axisEnds } from './NumberDetail.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Section from './grain/Section.jsx'
import Glyph from './grain/Glyph.jsx'
import Banner from './grain/Banner.jsx'
import Bars from './grain/Bars.jsx'
import DayDots from './grain/DayDots.jsx'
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
  backfillWithFeedback,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { withinRange } from '../utils/analytics.js'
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
import { formatNum, formatReading } from '../utils/format.js'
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
import { TrackerSettings, configLine, specItems } from './TrackerSettings.jsx'
export { TrackerSettings }

// The tracker detail sheet in GRAIN. Two screens behind one sheet: the DATA view
// (the goal reading, the trend, the stat rows, the calendar — and ONE input, the
// entry bar in the sticky footer at the thumb) and the SETTINGS view, reached by
// the "Full spec" link — because rule 5 says nothing about a tracker is gated:
// the settings screen opens with the tracker's complete SpecList.

const round2 = (n) => Math.round(n * 100) / 100

const RANGE_DAYS = { week: 7, month: 30, year: 365 }
const RANGE_OPTIONS = [
  { value: 'week', label: 'Week', short: '7d' },
  { value: 'month', label: 'Month', short: '30d' },
  { value: 'year', label: 'Year', short: '1y' },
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

// The Number data view. THE ROW IS THE CONTROL — and there is exactly ONE such
// row per sheet: the entry bar in the sticky footer, at the thumb. This body
// used to draw a second copy of it under a "READING" head, so Water read
// "Today / 1,250 ml" here and "Water / running total / 1,260 ml" in the footer
// 900px below — two controls, both labelled today, half a glass apart — and
// Mood rendered the same ten-tooth comb twice. Past days are edited from
// History, which the Last-28-days head links to.
function NumberData({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const method = inputMethodOf(tracker) || 'value'
  const [range, setRange] = useState('month')
  useEffect(() => {
    setRange('month')
  }, [tracker.uri])

  const status = deriveGoalStatus(tracker, entries)
  const goal = v.goal
  // Connected trackers are auto-tracked (the store refuses manual writes) and
  // archived trackers are retired — both say so instead of offering an input.
  const readOnly = hasConnection(tracker) || !!v.archivedAt

  // Reach reference line only for per-reading targets — a cumulative (sum)
  // target lives on another axis and would flatten the daily series.
  const goalRef =
    status.type === 'reach' && (goal?.aggregation || 'latest') !== 'sum' && Number.isFinite(status.target)
      ? status.target
      : null

  // An unlogged day is a zero for a counter and a gap for a measure — either
  // way it keeps its slot, so the chart draws the window it names.
  const emptyDay = emptyDayValue(tracker)
  const bars = useMemo(
    () => barsFor(entries, { rangeDays: RANGE_DAYS[range] || 30, scale, empty: emptyDay }),
    [entries, range, scale, emptyDay],
  )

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

      {/* The range control rides the head of the section it governs — a
          floating segmented between two blocks hugged neither. */}
      <Section
        label={RANGE_LABEL[range]}
        action={<Segmented compact value={range} onChange={setRange} options={RANGE_OPTIONS} ariaLabel="Chart range" />}
      >
        {hasReading(bars) ? (
          <Bars
            data={bars}
            goal={goalRef}
            axis={axisEnds(bars)}
            format={(x) => formatReading(round2(x), v.unit)}
            ariaLabel={RANGE_LABEL[range]}
          />
        ) : (
          <EmptyState bare>
            {entries.length
              ? 'Nothing logged in this range. Try a wider one above.'
              : hasConnection(tracker)
                ? 'Connected. Data appears after the next sync.'
                : v.archivedAt
                  ? 'Nothing was logged.'
                  : 'Nothing logged yet — use the bar at the bottom.'}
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

      <Section label="Last 28 days">
        <DayDots days={dayStates(entries, 28)} ariaLabel="Last 28 days" />
        {/* The way to a past day, now that the body draws no second input: a
            real 2u target, not a 1u read-only row beside a head action doing
            the same job. */}
        <Group top>
          <Row
            icon={<History size={16} />}
            label="All days"
            sub={readOnly ? 'Read every day logged' : 'Read, edit, or log a day you missed'}
            value={`${entries.length} ${entries.length === 1 ? 'log' : 'logs'}`}
            tone="quiet"
            chevron
            onPress={() => openHistory(tracker.uri)}
          />
        </Group>
      </Section>
    </>
  )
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
      // Resume the match the list badges "live" — one shared resolver, so the
      // button at the thumb and the badge in the list can never mean different
      // scorecards.
      const liveRkey = liveMatchRkey(entries)
      footer = (
        <Btn variant="primary" block icon={<Trophy size={16} />} onClick={() => openScorecard(tracker.uri, liveRkey)}>
          {liveRkey ? 'Resume match…' : 'Start a match…'}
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

  // ONE rule per seam: the list/dataset/game timelines close on their last
  // row's own bottom hairline (raw units, not a Group run), so the spec row
  // opening with a top hairline stacked two rules across one 14px gap. Where
  // the block above ends hairline-less (Number's Group last-child, project,
  // an EmptyState when the timeline is empty) the opener stays.
  const specTop = !(['list', 'dataset', 'game'].includes(substrate) && entries.length > 0)
  const specRow =
    tracker && view === 'data' ? (
      <Group top={specTop}>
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
            {/* ListDetail owns its whole stat block. Split across two Groups it
                rendered "entries 6 / active days 6" and then, after a 1u gap,
                "day streak 6" — one run of numbers broken in half by a seam. */}
            {substrate === 'list' && <ListDetail tracker={tracker} entries={entries} />}
            {substrate === 'dataset' && <StructuredDetail tracker={tracker} entries={entries} />}
            {substrate === 'game' && <GameDetail tracker={tracker} entries={entries} />}
            {/* "done 2 / total 4 / linked 0 / to go 2" said the same fact four
                more times under a head already reading "Project · 2 of 4 done",
                and "linked 0" exposed internal vocabulary with nothing in it.
                ProjectDetail's own Complete row is the derived reading. */}
            {substrate === 'project' && <ProjectDetail tracker={tracker} />}
            {specRow}
          </div>
        ))}
    </Sheet>
  )
}
