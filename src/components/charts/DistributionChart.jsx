import Distribution from '../grain/Distribution.jsx'

// Category split for a List's choices or a Time tracker's categories. `data` =
// [{ label, count, pct }] (or `seconds` via `valueKey`) from
// analytics.distributionByChoice / analytics.durationByCategory; a null label is
// the uncategorized bucket.
//
// GRAIN: the `Distribution` primitive — one 2u row per category: name, a 3px
// proportion bar, the reading. The percentage rides the value (it is derived
// from the same number, so it costs no extra column). `color` is accepted for
// call-site compatibility and ignored.
export default function DistributionChart({ data = [], color, valueKey = 'count', format, onSelect }) {
  if (!data.length) return <p className="g-lede">No choices logged yet.</p>

  const items = data.map((d, i) => ({
    key: d.label ?? `uncategorized-${i}`,
    label: d.label ?? 'Uncategorized',
    value: Number(d[valueKey]) || 0,
  }))
  const total = items.reduce((a, b) => a + b.value, 0)
  const read = (v) => {
    const base = format ? format(v) : String(v)
    return total > 0 ? `${base} · ${Math.round((v / total) * 100)}%` : base
  }

  return <Distribution items={items} total={total} format={read} onSelect={onSelect} />
}
