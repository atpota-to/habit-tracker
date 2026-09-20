import { useMemo } from 'react'
import { max } from 'd3-array'
import FlatBars from './FlatBars.jsx'
import { capBars, formatNum } from '../../utils/insightsView.js'

/**
 * A dated series of real values — `points` = `[{ key, date, value }]` oldest →
 * newest from `analytics.series`. d3 owns the domain; a null point is an
 * unlogged day (`analytics.fillDays`), a gap, never a zero.
 *
 * MULTITRACK has no line mark and no area fill: a series is one FLAT BAR per
 * day in the track's tape label, its goal a dashed ink line. `area` stays in
 * the signature because the widget lexicon still stores the line/area
 * distinction; both draw the same honest bars.
 *
 * A number or time track reads this as a LANE instead (`usesTimeline`), so
 * what reaches here is a list or a dataset — a count per day — plus any
 * legacy widget the timeline path declines.
 */
export default function LineChart({ points = [], area = false, goal = null, label, format = formatNum, cap = 14, ariaLabel }) {
  const top = useMemo(() => max(points, (p) => (p?.value == null ? undefined : Number(p.value))) ?? 0, [points])
  const { rows, of } = useMemo(() => capBars(points, cap), [points, cap])

  if (!points.length) return <p className="mt-meta mt-dim">Nothing logged yet.</p>

  // A cap that trims says so: a chart never drops days in silence.
  const note = of > rows.length ? `the last ${rows.length} days of ${of}` : null

  const dayLabel = (p) =>
    p.date instanceof Date ? p.date.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : p.key

  return (
    <FlatBars
      rows={rows.map((p) => ({ key: p.key, label: dayLabel(p), value: p.value, empty: p.empty }))}
      max={top > 0 ? top : undefined}
      label={label}
      goal={goal}
      note={note}
      format={format}
      ariaLabel={ariaLabel || (area ? 'Daily readings' : 'Daily readings')}
    />
  )
}
