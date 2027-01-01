// A tracker's trends on its page (P24.2, D-49; no artboard: spec §6 "Trends
// and Insights"): one chart of the whole history the reader can range over
// (4 weeks by day, 3 months by week, a year by month, all of it), three
// figures beside it, and the days of the week against each other. The month
// under it is shaded by how much each day held (TrackerBody's MonthSection
// asks `trends.basis`).
//
//   const trends = useTrends(tracker, entries, { now, viewer, hold })
//   <TrendsSection trends={trends} tracker={tracker} headingLevel={2} editable />
//   <WeekdaysSection trends={trends} tracker={tracker} headingLevel={2} />
//
// Every word and every number is utils/trend.js's; this file draws them.
// Derived on the device from the entries it is given and stored nowhere: a
// chart is not a record. The range and the pick are this page's own state.
//
// Whose entries: your own tracker's are the store's, whole rows with their
// private parts joined; someone else's (`viewer`) are what they may read
// (fieldPrivacy#viewerRows), and a trend that would read a private column
// counts the rows instead. A trend reading a private column waits while the
// parts load (`hold: 'loading'`: a block the chart's size, never a zero,
// architecture rule 9); where they can't be read on this device it charts
// what the device can read, as another reader would see it.
//
// With a picked bar the readout under the chart says its figure, its week
// and how it stood against the goal. The pick follows the pointer and the
// arrow keys (ui/charts/SeriesChart is one tab stop), and rests on the
// newest bar with something in it, so a value is never behind a hover.
import { useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Icons, Loading, Section, Segmented, SeriesChart, Skeleton, Tick, WeekdayBars } from '../../ui'
import { useReader } from '../../hooks/useReader.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { insightsPath } from '../../app/nav.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { trendBasis, trendModel, trendReadsPrivate, weekdayModel } from '../../utils/trend.js'
import KeepOnBoard from './KeepOnBoard.jsx'
import s from './Trends.module.css'

const CHART_HEIGHT = 200

/**
 * A tracker's trend for its page: what it counts, the range picked, the
 * chart's model and the weekdays'.
 *
 * @param {object} tracker
 * @param {Array} entries
 * @param {{ now: Date, viewer?: boolean, hold?: null|'loading'|'unavailable', off?: boolean }} opts
 *   `hold`: where the private parts stand for your own tracker
 *   (usePrivatePartsHold), or 'loading' while someone else's entries are
 *   read. `off`: work nothing out (the inspector draws no trends).
 * @returns {{ basis, model, weekdays, range, setRange, waiting }}
 *   `basis` is null while the trend waits (the month stays unshaded).
 */
export function useTrends(tracker, entries, { now, viewer = false, hold = null, off = false } = {}) {
  const [range, setRange] = useState(null)
  const reader = useReader()
  const own = useMemo(() => (off ? null : trendBasis(tracker, { viewer })), [off, tracker, viewer])
  const priv = !viewer && !!own && trendReadsPrivate(tracker, own)
  // Your own private column on a device that can't read the parts: chart what it can read.
  const basis = useMemo(() => (priv && hold === 'unavailable' ? trendBasis(tracker, { viewer: true }) : own), [priv, hold, own, tracker])
  const waiting = !!basis && hold === 'loading' && (viewer || priv)
  const day = now ? `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}` : ''
  const model = useMemo(
    () => (basis && !waiting ? trendModel(tracker, entries, { range: range || undefined, now, viewer, basis }) : null),
    // `day`, not `now`: a trend changes with the day, not the minute. `reader`: whose units it reads in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [basis, waiting, tracker, entries, range, day, viewer, reader],
  )
  const weekdays = useMemo(
    () => (model ? weekdayModel(tracker, entries, { range: model.range, now, viewer, basis }) : null),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [model, tracker, entries, day, viewer, basis, reader],
  )
  return { basis: waiting ? null : basis, model, weekdays, range: model?.range || range, setRange, waiting }
}

function Stat({ stat }) {
  return (
    <div className={s.stat}>
      <dt className={s.statLabel}>{stat.label}</dt>
      <dd className={s.statValue}>
        <Tick>{stat.value}</Tick>
        {(stat.unit || stat.suffix) && <span className={s.statUnit}>{[stat.unit, stat.suffix].filter(Boolean).join(' ')}</span>}
      </dd>
    </div>
  )
}

/**
 * The Trends section: the figures, the range, the chart, the picked bar in
 * words, and for your own tracker the ways on (Keep on a board, Compare in
 * Insights). Nothing for a tracker with no trend yet (fewer than two days
 * logged, or a project).
 */
export function TrendsSection({ trends, tracker, headingLevel = 2, editable = false }) {
  const { model, waiting, setRange } = trends
  // The pick belongs to one range: another range starts on its own newest bar.
  const [pick, setPick] = useState({ range: null, index: null })
  const phone = useIsMobile()
  if (waiting) {
    return (
      <Section title="Trends" headingLevel={headingLevel}>
        <Loading label="Loading the trends">
          <Skeleton height={CHART_HEIGHT + 96} radius="var(--r-card)" />
        </Loading>
      </Section>
    )
  }
  if (!model) return null
  const index = pick.range === model.range && pick.index != null && pick.index < model.points.length ? pick.index : model.pick
  const p = model.points[index]
  const anySaid = model.points.some((x) => x.said)
  const words = (i) => {
    const x = model.points[i]
    return x ? `${x.when}: ${x.text}${x.note ? `, ${x.note}` : ''}` : ''
  }
  // The range sits beside the heading on a wide page, so the figures keep
  // one line whatever they say; on a phone it is a full row under them.
  const ranges = model.ranges.length > 1 && (
    <div className={s.range}>
      <Segmented kind="filter" label="Show the trend over" value={model.range} onChange={setRange} items={model.ranges} stretch={phone} />
    </div>
  )
  return (
    <Section title="Trends" headingLevel={headingLevel} data-label={colorIdOf(tracker)} action={(!phone && ranges) || undefined}>
      <div className={s.top}>
        <dl className={s.stats}>
          {model.stats.map((st) => (
            <Stat key={st.label} stat={st} />
          ))}
        </dl>
        {phone && ranges}
      </div>
      <SeriesChart
        className={s.chart}
        kind={model.kind}
        points={model.points}
        axis={model.axis}
        reference={model.reference}
        picked={index}
        onPick={(i) => setPick({ range: model.range, index: i })}
        valueText={words}
        label={model.label}
        height={CHART_HEIGHT}
        drawKey={model.range}
      />
      <div className={s.readout}>
        <p className={s.readLine}>
          <span className={s.swatch} aria-hidden="true" />
          <Tick className={s.readValue}>{p.text}</Tick>
          <span className={s.readWhen}>{p.when}</span>
          {p.note && <span className={s.readNote}>{p.note}</span>}
        </p>
        {anySaid && <p className={s.said}>{p.said}</p>}
      </div>
      {editable && (
        <div className={s.links}>
          {!tracker.space && <KeepOnBoard tracker={tracker} model={model} basis={trends.basis} />}
          <Button variant="text" size="sm" href={insightsPath({ a: tracker.rkey })} linkAs={Link} iconEnd={<Icons.chevronRight size={16} />}>
            Compare in Insights
          </Button>
        </div>
      )}
    </Section>
  )
}

/** The days of the week against each other, over the range the chart is on. */
export function WeekdaysSection({ trends, tracker, headingLevel = 2 }) {
  const w = trends.weekdays
  if (!w) return null
  return (
    <Section title="By day of the week" headingLevel={headingLevel} data-label={colorIdOf(tracker)}>
      <WeekdayBars className={s.weekdays} days={w.days} max={w.max} label={w.label} drawKey={trends.model?.range} />
      <p className={s.caption}>{w.caption}</p>
    </Section>
  )
}
