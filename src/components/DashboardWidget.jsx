import { useMemo } from 'react'
import { useTrackers, useClock } from '../state/trackerStore.js'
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
  durationByCategory,
  distributionByChoice,
} from '../utils/analytics.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { labelOf } from '../utils/labels.js'
import { marksFor, windowFor, labelForWindow } from '../utils/timeline.js'
import {
  NO_CONFIG,
  NO_ENTRIES,
  PERIOD_WORD,
  STAT_WORD,
  TYPE_WORD,
  computeStat,
  emptyDayValue,
  goalLineOf,
  hasReading,
  projectSeries,
  rangeWord,
  splitWord,
  timelineZoom,
  usesTimeline,
} from '../utils/insightsView.js'
import Sw from './mt/Sw.jsx'
import Btn from './mt/Btn.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import LineChart from './charts/LineChart.jsx'
import BarChart from './charts/BarChart.jsx'
import CalendarHeatmap from './charts/CalendarHeatmap.jsx'
import DistributionChart from './charts/DistributionChart.jsx'

/**
 * ONE WIDGET — MULTITRACK §G "Charts (insights)".
 *
 * A caps line (the track's swatch, its name, the mark and the scope), the
 * headline figure under it, then the chart. No card, no panel, no tint: the
 * head's rule is the whole frame, and the only colour on the block is the
 * track's tape label on its marks.
 *
 * A `line`/`area` widget on a NUMBER or TIME track is not a chart at all — it
 * is a LANE, so it draws through the timeline engine at `mini` size. The
 * stored `type` is untouched (the widget lexicon's enum has no `timeline`
 * member); only the rendering follows the substrate.
 */
export default function DashboardWidget({ widget, editing, onEdit }) {
  const { trackers, entriesByTracker } = useTrackers()
  const { running } = useClock()
  const { session } = useAuth()
  const now = useMemo(() => new Date(), [])

  const cfg = widget.value?.config || NO_CONFIG
  const type = widget.value?.type || 'line'
  const trackerUri = widget.value?.tracker
  const tracker = trackers.find((t) => t.uri === trackerUri) || null
  const rawEntries = entriesByTracker[trackerUri] || NO_ENTRIES
  const substrate = substrateOf(tracker)
  const label = labelOf(tracker)

  const asLane = usesTimeline(type, substrate)
  const zoom = timelineZoom(cfg.rangeDays)

  const goalStatus = useMemo(() => (tracker ? deriveGoalStatus(tracker, rawEntries) : null), [tracker, rawEntries])
  const goalLine = goalLineOf(goalStatus)

  const projected = useMemo(
    () => (tracker ? projectSeries(substrate, rawEntries, tracker, cfg) : { entries: NO_ENTRIES, scale: 0, unit: '' }),
    [substrate, rawEntries, tracker, cfg]
  )
  const entries = projected.entries
  const scale = projected.scale

  // Time series are whole seconds: a headline reads as a duration, never as a
  // bare five-figure number.
  const isTime = substrate === 'time'
  const fmtValue = isTime ? formatDuration : formatNum
  // A time track's streak counts SESSIONS PER DAY, not summed seconds (the
  // same series goals.js counts).
  const streakEntries = useMemo(() => (isTime ? dailyItemCounts(rawEntries) : entries), [isTime, rawEntries, entries])

  // A count reads from zero — its distance from zero IS the reading. A measure
  // (weight, seconds) lets the bars decide, and its unlogged day is a gap.
  const isCount = substrate === 'list' || (substrate === 'dataset' && (cfg.basis || 'count') === 'count')
  const emptyDay = isCount || isTime ? 0 : emptyDayValue(tracker)

  const name = tracker?.value?.name || 'Untitled'
  const heading = widget.value?.title || name
  const kindWord =
    type === 'bar'
      ? `${PERIOD_WORD[cfg.period || 'week'] || 'Weekly'} bars`
      : type === 'stat'
        ? STAT_WORD[cfg.stat || 'total']
        : type === 'distribution'
          ? splitWord(substrate)
          : asLane
            ? 'Lane'
            : TYPE_WORD[type] || 'Days'
  // The scope only prints when it says something: a lane names its window, a
  // ranged chart names its range, and "all time" is the silent default (the
  // figure line already reads "over 49 days").
  const scope = asLane
    ? labelForWindow(zoom, windowFor(zoom, now, now))
    : type === 'stat' || type === 'distribution' || !cfg.rangeDays
      ? null
      : rangeWord(cfg.rangeDays)

  // The headline figure, and the same figure the share text carries.
  const statKind = type === 'stat' ? cfg.stat || 'total' : goalOf(tracker)?.type === 'streak' ? 'streak' : 'total'
  const headline = useMemo(
    () => (tracker ? computeStat(statKind, entries, scale, projected.unit, tracker, fmtValue, streakEntries) : null),
    [tracker, statKind, entries, scale, projected.unit, fmtValue, streakEntries]
  )

  const laneWindow = useMemo(() => (asLane ? windowFor(zoom, now, now) : null), [asLane, zoom, now])
  const laneMarks = useMemo(
    () =>
      asLane && tracker
        ? marksFor(tracker, rawEntries, { zoom, window: laneWindow, now, runningTimer: running })
        : NO_ENTRIES,
    [asLane, tracker, rawEntries, zoom, laneWindow, now, running]
  )
  const laneTracks = useMemo(
    () => (tracker ? [{ uri: tracker.uri, name, color: tracker.value?.color || null }] : []),
    [tracker, name]
  )

  const body = useMemo(() => {
    if (!tracker) {
      return <p className="mt-meta mt-dim">This track was deleted. Edit this chart or remove it from the report.</p>
    }
    if (asLane) {
      return (
        <Timeline
          className="mt-chart-lane"
          size="mini"
          zoom={zoom}
          window={laneWindow}
          now={now}
          tracks={laneTracks}
          marksByTrack={{ [tracker.uri]: laneMarks }}
          labelCol={0}
          rulerLabel=""
          playheadLabel=""
        />
      )
    }
    if (type === 'distribution') {
      if (isTime) {
        return (
          <DistributionChart
            data={durationByCategory(rawEntries)}
            valueKey="seconds"
            format={formatDuration}
            label={label}
            ariaLabel={`${heading} by category`}
          />
        )
      }
      return <DistributionChart data={distributionByChoice(rawEntries)} label={label} ariaLabel={`${heading} by choice`} />
    }
    // A FIGURE widget is the figure line and nothing else: the head already
    // names which figure it is, and printing it twice (once at 28px, once in
    // a row) says nothing the first line did not.
    if (type === 'stat') return null
    if (type === 'heatmap') {
      const weeks = cfg.rangeDays ? Math.max(4, Math.ceil(cfg.rangeDays / 7)) : 26
      return (
        <CalendarHeatmap
          cells={calendarCells(entries, { weeks, scale })}
          label={label}
          ariaLabel={`${heading} — days logged`}
        />
      )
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
      if (!hasReading(bars)) return <p className="mt-meta mt-dim">Nothing logged yet.</p>
      return (
        <BarChart
          bars={bars}
          label={label}
          period={cfg.period || 'week'}
          goal={cfg.showGoal ? goalLine : null}
          format={isTime ? formatDuration : formatNum}
          ariaLabel={heading}
        />
      )
    }
    // The fallback: a substrate the lane path declines (a legacy widget bound
    // to a project or a game track) still draws one flat bar per day.
    const pts = series(entries, { rangeDays: cfg.rangeDays || 0, scale, fill: true, empty: emptyDay })
    if (!hasReading(pts)) return <p className="mt-meta mt-dim">Nothing logged yet.</p>
    return (
      <LineChart
        points={pts}
        area={type === 'area'}
        label={label}
        goal={cfg.showGoal ? goalLine : null}
        format={isTime ? formatDuration : formatNum}
        ariaLabel={heading}
      />
    )
  }, [
    tracker,
    asLane,
    zoom,
    laneWindow,
    laneTracks,
    laneMarks,
    now,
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
    emptyDay,
    label,
  ])

  // Share this widget's headline to Bluesky (with an OG card image) — the same
  // payload the Insights tab has always sent.
  const shareWidget = () => {
    if (!tracker || !headline) return
    const valueText = `${headline.value}${headline.unit ? ` ${headline.unit}` : ''}`.trim()
    const og = {
      kind: 'log',
      title: heading,
      value: valueText,
      subtitle: headline.sublabel || undefined,
      handle: session?.handle,
    }
    const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: '/insights' })
    openBskyCompose({
      kind: 'log',
      message: widgetPostText({ title: heading, valueText, sublabel: headline.sublabel }),
      embed: widgetCardEmbed({ link, title: heading, valueText }),
      link,
      ogImageUrl: ogImageUrl(og),
    })
  }

  return (
    <div className="mt-chart">
      <div className="mt-chart-head">
        <span className="mt-caps mt-chart-name">
          <Sw label={tracker} size="s" />
          <span>
            {heading} · {kindWord}
            {scope ? ` · ${scope}` : ''}
          </span>
        </span>
        {/* Tools only where the widget is live: the sheet's preview renders
            without `editing`, so an unsaved chart carries no working words. */}
        {editing ? (
          <span className="mt-chart-tools">
            <Btn variant="text" size="s" onClick={onEdit} ariaLabel={`Edit the ${heading} chart`}>
              Edit
            </Btn>
            {tracker ? (
              <Btn variant="text" size="s" onClick={shareWidget} ariaLabel={`Share ${heading} to Bluesky`}>
                Share to Bluesky
              </Btn>
            ) : null}
          </span>
        ) : null}
      </div>

      {headline ? (
        <div className="mt-chart-fig">
          <span className="mt-fig mt-num">{headline.value}</span>
          {headline.unit ? <span className="mt-meta mt-dim">{headline.unit}</span> : null}
          {headline.sublabel ? <span className="mt-meta mt-dim">· {headline.sublabel}</span> : null}
        </div>
      ) : null}

      {body ? <div className="mt-chart-body">{body}</div> : null}
    </div>
  )
}
