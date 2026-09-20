import FlatBars from './FlatBars.jsx'
import { tintFor } from '../../utils/labels.js'

/**
 * The split: a List's choices, or a Time track's categories.
 *
 * `data` = `[{ label, count|seconds, pct }]` from
 * `analytics.distributionByChoice` / `analytics.durationByCategory`; a null
 * label is the uncategorised bucket.
 *
 * Drawn as FLAT BARS in ONE colour — the track's tape label, each category at
 * its own tint (§A.2: 1, .7, .45, .3, .2, .15 in category order). Never a
 * second hue, never a ring, never a legend with dots: the row carries its own
 * name and its own figure.
 */
export default function DistributionChart({ data = [], label, valueKey = 'count', format, ariaLabel }) {
  if (!data.length) return <p className="mt-meta mt-dim">Nothing logged yet.</p>

  const items = data.map((d, i) => ({
    key: d.label ?? `uncategorised-${i}`,
    label: d.label ?? 'Uncategorised',
    value: Number(d[valueKey]) || 0,
    tint: tintFor(label, i),
  }))
  const total = items.reduce((a, b) => a + b.value, 0)
  const read = (v) => {
    const base = format ? format(v) : String(v)
    return total > 0 ? `${base} · ${Math.round((v / total) * 100)}%` : base
  }

  return (
    <FlatBars
      rows={items}
      max={total > 0 ? Math.max(...items.map((i) => i.value)) : undefined}
      label={label}
      format={read}
      keyCol="88px"
      valueCol="96px"
      ariaLabel={ariaLabel || 'Split by category'}
    />
  )
}
