import { useMemo } from 'react'
import { Pencil, Share2 } from 'lucide-react'
import { useTrackers } from '../state/trackerStore.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { useAuth } from '../hooks/useAuth.js'
import { openBskyCompose } from '../state/uiStore.js'
import { widgetPostText, widgetCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { formatNum } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import {
  series,
  buckets,
  calendarCells,
  dailyItemCounts,
  dailyDurationTotals,
  durationByCategory,
  fieldSeries,
  rollupSeries,
  distributionByChoice,
} from '../utils/analytics.js'
import { deriveGoalStatus } from '../utils/goals.js'
import {
  habitStreak,
  habitPeriod,
  habitTarget,
  successCount,
  loggedPeriodCount,
} from '../utils/metrics.js'
import Row from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import LineChart from './charts/LineChart.jsx'
import BarChart from './charts/BarChart.jsx'
import CalendarHeatmap from './charts/CalendarHeatmap.jsx'
import StatCard from './charts/StatCard.jsx'
import DistributionChart from './charts/DistributionChart.jsx'
import { emptyDayValue, hasReading } from './NumberDetail.jsx'

// The subtitle is the only thing telling the reader what they are looking at,
// so it names the MARK THAT IS DRAWN, not the stored `type` id. Grain retired
// line and area marks — both render as one flat bar per day — so both say so.
// The ids stay untouched: `type` is lexicon-backed.
const TYPE_LABEL = {
  heatmap: 'Calendar',
  line: 'Daily bars',
  area: 'Daily bars',
  bar: 'Bars',
  stat: 'Number',
  distribution: 'Distribution',
}
// A `bar` widget buckets by period — say which, since that is the whole config.
const PERIOD_LABEL = { day: 'Daily', week: 'Weekly', month: 'Monthly', year: 'Yearly' }
// Stable identities for absent data, so the useMemos below actually hold for
// widgets whose tracker has no entries (a fresh `[]` per render would bust them).
const EMPTY_ENTRIES = []
const EMPTY_CFG = {}
const STAT_LABEL = {
  total: 'Total',
  average: 'Average',
  current: 'Current',
  streak: 'Streak',
  best: 'Best day',
  days: 'Days logged',
  rate: 'Success rate',
}

// Project a tracker's raw entries into the numeric series the charts consume,
// per substrate. Returns { entries, scale, unit } where `entries` is the
// standard [{ value:{ date, value } }] shape and `scale` decodes value.value.
//   - number:  raw entries at the tracker scale
//   - time:    summed seconds-per-local-day (real whole seconds, scale 0)
//   - list:    items-written-per-day (real counts, scale 0)
//   - dataset: cfg.basis selects row count | a field | a rollup (all real, scale 0)
function projectSeries(substrate, rawEntries, tracker, cfg) {
  const v = tracker?.value || {}
  if (substrate === 'time') {
    return { entries: dailyDurationTotals(rawEntries), scale: 0, unit: '' }
  }
  if (substrate === 'list') {
    return { entries: dailyItemCounts(rawEntries), scale: 0, unit: 'entries' }
  }
  if (substrate === 'dataset') {
    const basis = cfg.basis || 'count'
    if (basis === 'field' && cfg.fieldKey) {
      const f = (v.fields || []).find((x) => x.key === cfg.fieldKey)
      return { entries: fieldSeries(rawEntries, cfg.fieldKey, f?.scale || 0), scale: 0, unit: f?.unit || '' }
    }
    if (basis === 'rollup' && cfg.fieldKey) {
      const r = (v.rollups || []).find((x) => x.key === cfg.fieldKey)
      const fieldScales = {}
      for (const f of v.fields || []) fieldScales[f.key] = f.scale || 0
      return { entries: r ? rollupSeries(rawEntries, r, fieldScales) : EMPTY_ENTRIES, scale: 0, unit: r?.unit || '' }
    }
    return { entries: dailyItemCounts(rawEntries), scale: 0, unit: 'rows' }
  }
  // number (default)
  return { entries: rawEntries, scale: v.scale || 0, unit: v.unit || '' }
}

// Compute a stat widget's headline { value, unit, sublabel }. `fmt` renders the
// value-bearing stats (total/average/current/best) — formatDuration for a Time
// tracker's seconds, formatNum otherwise; count/percent stats stay formatNum.
// `streakEntries` is the series streak/rate stats count over — it can differ
// from the value series: a Time tracker's streak counts SESSIONS PER DAY
// (dailyItemCounts), not summed seconds, matching goals.js deriveStreak.
function computeStat(stat, entries, scale, unit, tracker, fmt = formatNum, streakEntries = entries) {
  const pts = series(entries, { scale })
  const vals = pts.map((p) => p.value)
  const sum = vals.reduce((s, v) => s + v, 0)
  switch (stat) {
    case 'average':
      return { value: fmt(vals.length ? sum / vals.length : 0), unit, sublabel: `over ${vals.length} days` }
    case 'current':
      return { value: fmt(vals.length ? vals[vals.length - 1] : 0), unit, sublabel: pts.length ? pts[pts.length - 1].key : '' }
    case 'best':
      return { value: fmt(vals.length ? Math.max(...vals) : 0), unit, sublabel: 'best single day' }
    case 'days':
      return { value: formatNum(new Set(pts.map((p) => p.key)).size), unit: '', sublabel: 'days logged' }
    case 'streak': {
      const s = habitStreak(streakEntries, habitPeriod(tracker), habitTarget(tracker))
      return { value: formatNum(s), unit: '', sublabel: `${habitPeriod(tracker)} streak` }
    }
    case 'rate': {
      const period = habitPeriod(tracker)
      const target = habitTarget(tracker)
      const done = successCount(streakEntries, period, target)
      const logged = loggedPeriodCount(streakEntries, period)
      return { value: logged ? Math.round((100 * done) / logged) : 0, unit: '%', sublabel: `${done}/${logged} ${period}s met` }
    }
    default:
      return { value: fmt(sum), unit, sublabel: `over ${new Set(pts.map((p) => p.key)).size} days` }
  }
}

// One widget: a 2u header row (name · what it plots, then its actions) over a
// flat chart. GRAIN — no card, no panel, no per-substrate tint; the hairline
// under the header is the whole frame. `hero` marks the report's headline widget
// (index 0), which spans the grid and prints its number in full.
export default function DashboardWidget({ widget, hero, editing, onEdit }) {
  const { trackers, entriesByTracker } = useTrackers()
  const { session } = useAuth()
  const cfg = widget.value?.config || EMPTY_CFG
  const type = widget.value?.type || 'line'
  const trackerUri = widget.value?.tracker
  const tracker = trackers.find((t) => t.uri === trackerUri) || null
  const rawEntries = entriesByTracker[trackerUri] || EMPTY_ENTRIES
  const substrate = substrateOf(tracker)

  // Real goal target line (reach/limit) or null. Renders nothing for no-goal
  // (deriveGoalStatus returns type==='none' with target null) per R12.
  const goalLine = useMemo(() => {
    if (!tracker) return null
    const s = deriveGoalStatus(tracker, rawEntries)
    if (!s || s.type === 'none' || s.indeterminate) return null
    return s.target != null ? s.target : null
  }, [tracker, rawEntries])

  const projected = useMemo(
    () => (tracker ? projectSeries(substrate, rawEntries, tracker, cfg) : { entries: EMPTY_ENTRIES, scale: 0, unit: '' }),
    [substrate, rawEntries, tracker, cfg]
  )
  const entries = projected.entries
  const scale = projected.scale
  // Time series are whole seconds — headline stats read as durations, not raw
  // numbers (the substrate contract: second-counts never print bare).
  const isTime = substrate === 'time'
  // Every stat prints the exact grouped figure, hero or not — a headline the
  // user reads against a goal must not be rounded off to "2k".
  const fmtValue = isTime ? formatDuration : formatNum
  // Time streak/rate stats count sessions per day, not summed seconds (goals.js parity).
  const streakEntries = isTime ? dailyItemCounts(rawEntries) : entries

  // A count series (items per day, dataset rows) reads from zero — its distance
  // from zero IS the reading. Measures (weight, seconds) let Bars decide.
  const isCount = substrate === 'list' || (substrate === 'dataset' && (cfg.basis || 'count') === 'count')
  const baseline = isCount ? 0 : 'auto'
  // The same split decides what an UNLOGGED day is worth, so a chart draws the
  // window it names instead of collapsing to its handful of logged days: a
  // count's empty day is a real zero, a measure's is a gap (analytics.fillDays).
  const emptyDay = isCount || isTime ? 0 : emptyDayValue(tracker)

  const heading = widget.value?.title || tracker?.value?.name || TYPE_LABEL[type] || 'Widget'
  const markLabel = type === 'bar' ? `${PERIOD_LABEL[cfg.period || 'week'] || 'Weekly'} bars` : TYPE_LABEL[type]
  const subtitle = tracker
    ? type === 'stat'
      ? STAT_LABEL[cfg.stat || 'total']
      : `${markLabel}${cfg.rangeDays ? ` · ${cfg.rangeDays}d` : ''}`
    : 'Tracker unavailable'

  const body = useMemo(() => {
    if (!tracker) {
      return <p className="g-lede">This tracker was deleted. Edit or remove this widget.</p>
    }
    if (type === 'distribution') {
      // Time: where-the-time-went by category (seconds, duration-formatted);
      // List: how often each choice was logged (counts).
      if (isTime) {
        const dist = durationByCategory(rawEntries)
        return <DistributionChart data={dist} valueKey="seconds" format={formatDuration} />
      }
      const dist = distributionByChoice(rawEntries)
      return <DistributionChart data={dist} />
    }
    if (type === 'stat') {
      const s = computeStat(cfg.stat || 'total', entries, scale, projected.unit, tracker, fmtValue, streakEntries)
      return <StatCard value={s.value} unit={s.unit} label={STAT_LABEL[cfg.stat || 'total']} sublabel={s.sublabel} />
    }
    if (type === 'heatmap') {
      const weeks = cfg.rangeDays ? Math.max(4, Math.ceil(cfg.rangeDays / 7)) : 26
      const cells = calendarCells(entries, { weeks, scale })
      return <CalendarHeatmap cells={cells} ariaLabel={`${heading} — days logged`} />
    }
    if (type === 'bar') {
      // A period with nothing logged counts and sums to zero; it has no mean,
      // no best and no last reading at all — those are gaps.
      const agg = cfg.aggregation || 'sum'
      const bars = buckets(entries, {
        period: cfg.period || 'week',
        aggregation: agg,
        rangeDays: cfg.rangeDays || 0,
        scale,
        fill: true,
        empty: agg === 'count' ? 0 : agg === 'sum' ? emptyDay : null,
      })
      if (!hasReading(bars)) return <p className="g-lede">No data logged yet.</p>
      return (
        <BarChart
          bars={bars}
          baseline={cfg.aggregation === 'count' ? 0 : baseline}
          format={isTime ? formatDuration : formatNum}
          ariaLabel={heading}
        />
      )
    }
    // line / area
    const pts = series(entries, { rangeDays: cfg.rangeDays || 0, scale, fill: true, empty: emptyDay })
    if (!hasReading(pts)) return <p className="g-lede">No data logged yet.</p>
    return (
      <LineChart
        points={pts}
        area={type === 'area'}
        baseline={baseline}
        goal={cfg.showGoal ? goalLine : null}
        ariaLabel={heading}
      />
    )
  }, [
    tracker,
    type,
    cfg,
    entries,
    scale,
    rawEntries,
    projected.unit,
    goalLine,
    isTime,
    fmtValue,
    heading,
    streakEntries,
    baseline,
    emptyDay,
  ])

  // Share this widget's headline stat to Bluesky (with an OG card image).
  const shareWidget = () => {
    if (!tracker) return
    const statKind = type === 'stat' ? cfg.stat || 'total' : goalOf(tracker)?.type === 'streak' ? 'streak' : 'total'
    const s = computeStat(statKind, entries, scale, projected.unit, tracker, fmtValue, streakEntries)
    const valueText = `${s.value}${s.unit ? ` ${s.unit}` : ''}`.trim()
    const og = { kind: 'log', title: heading, value: valueText, subtitle: s.sublabel || undefined, handle: session?.handle }
    const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: '/insights' })
    const ogImage = ogImageUrl(og)
    openBskyCompose({
      kind: 'log',
      message: widgetPostText({ title: heading, valueText, sublabel: s.sublabel }),
      embed: widgetCardEmbed({ link, title: heading, valueText }),
      link,
      ogImageUrl: ogImage,
    })
  }

  return (
    <div>
      <Row units={2} rowClassName="g-row--pe">
        <span className="g-k g-k--stack g-grow">
          <b>{heading}</b>
          <span className="g-sub">{subtitle}</span>
        </span>
        {/* Tools only where the widget is live (a report): WidgetSheet's
            preview renders without `editing`, so an unsaved widget carries no
            working controls. Removal lives in the sheet's Danger section, not
            on every row. Flush-packed — a 44px target carries its own air. */}
        {editing && (
          <span style={{ display: 'flex', alignItems: 'center', gap: 0 }}>
            {tracker && (
              <Btn
                variant="quiet"
                size="sm"
                iconOnly
                icon={<Share2 size={15} />}
                onClick={shareWidget}
                title="Share to Bluesky"
                ariaLabel="Share to Bluesky"
              />
            )}
            <Btn
              variant="quiet"
              size="sm"
              iconOnly
              icon={<Pencil size={15} />}
              onClick={onEdit}
              title="Edit widget"
              ariaLabel="Edit widget"
            />
          </span>
        )}
      </Row>
      <div className="g-mt-3">{body}</div>
    </div>
  )
}
