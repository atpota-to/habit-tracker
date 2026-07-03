import { useEffect, useMemo } from 'react'

// Structured "which field/rollup/row-count does this goal measure?" step. Only
// shown for a dataset goal that binds to a scalar (reach/range/limit). Streak on a
// dataset is basis=count implicit, so this is skipped there. Emits the chosen
// binding AND the bound {scale, unit} up to GoalParamsForm so number conversions
// use the field's own scale. Controlled: `value` = { basis, key }; `onChange({
// basis, key, scale, unit })`.
const NUMERIC = ['number', 'rating', 'duration', 'toggle']

export default function GoalFieldBinding({ fields = [], rollups = [], goalType, value, onChange }) {
  const options = useMemo(() => {
    const opts = []
    if (goalType === 'reach') opts.push({ id: 'count::', basis: 'count', key: null, label: 'Count of rows', scale: 0, unit: 'rows' })
    for (const f of fields) {
      if (NUMERIC.includes(f.type)) opts.push({ id: `field:${f.key}`, basis: 'field', key: f.key, label: `${f.label || f.key}`, scale: f.scale || 0, unit: f.unit || '' })
    }
    for (const r of rollups || []) {
      opts.push({ id: `rollup:${r.key}`, basis: 'rollup', key: r.key, label: `${r.label || r.key} (rollup)`, scale: 0, unit: '' })
    }
    return opts
  }, [fields, rollups, goalType])

  const currentId = value?.basis === 'count' ? 'count::' : value?.basis ? `${value.basis}:${value.key}` : ''
  const selected = options.find((o) => o.id === currentId) || null

  // Default to the first available binding when none is chosen yet (or the current
  // one vanished because a field was removed).
  useEffect(() => {
    if (!selected && options.length) {
      const o = options[0]
      onChange({ basis: o.basis, key: o.key, scale: o.scale, unit: o.unit })
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [options, currentId])

  if (!options.length) {
    return (
      <p className="tiny muted" style={{ margin: 0 }}>
        Add a numeric field or a rollup first — a goal needs a number to measure.
      </p>
    )
  }

  return (
    <div className="field">
      <label>Measure</label>
      <select
        className="input log-select"
        value={selected ? selected.id : ''}
        onChange={(e) => {
          const o = options.find((x) => x.id === e.target.value)
          if (o) onChange({ basis: o.basis, key: o.key, scale: o.scale, unit: o.unit })
        }}
      >
        {options.map((o) => (
          <option key={o.id} value={o.id}>
            {o.label}
          </option>
        ))}
      </select>
    </div>
  )
}
