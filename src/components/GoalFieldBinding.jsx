import { useEffect, useMemo } from 'react'
import Words from './mt/Words.jsx'
import { Field } from './mt/Field.jsx'

/**
 * Which number a dataset goal reads — a field, a rollup, or the row count.
 *
 * Only a dataset goal that binds to a scalar (reach / range / limit) needs
 * one; a streak on a dataset counts rows and skips this. It emits the binding
 * AND the bound `{ scale, unit }` upward so the target converts at the field's
 * own decimals.
 *
 * MULTITRACK: a choice is a row of WORDS with an ink underline on the chosen
 * one (§C.5) — never a select, which is only for lists past about twelve.
 *
 * @param {Array} fields @param {Array} rollups
 * @param {string} goalType
 * @param {{basis,key}|null} value
 * @param {Function} onChange  ({ basis, key, scale, unit }) => void
 */
const NUMERIC = ['number', 'rating', 'duration', 'toggle']

export default function GoalFieldBinding({ fields = [], rollups = [], goalType, value, onChange }) {
  const options = useMemo(() => {
    const opts = []
    if (goalType === 'reach')
      opts.push({ id: 'count::', basis: 'count', key: null, label: 'Row count', scale: 0, unit: 'rows' })
    for (const f of fields) {
      if (NUMERIC.includes(f.type))
        opts.push({
          id: `field:${f.key}`,
          basis: 'field',
          key: f.key,
          label: f.label || f.key,
          scale: f.scale || 0,
          unit: f.unit || '',
        })
    }
    for (const r of rollups || []) {
      opts.push({ id: `rollup:${r.key}`, basis: 'rollup', key: r.key, label: r.label || r.key, scale: 0, unit: '' })
    }
    return opts
  }, [fields, rollups, goalType])

  const currentId = value?.basis === 'count' ? 'count::' : value?.basis ? `${value.basis}:${value.key}` : ''
  const selected = options.find((o) => o.id === currentId) || null

  // Default to the first binding when none is chosen yet, or when the chosen
  // one vanished because its field was removed.
  useEffect(() => {
    if (!selected && options.length) {
      const o = options[0]
      onChange({ basis: o.basis, key: o.key, scale: o.scale, unit: o.unit })
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [options, currentId])

  if (!options.length) {
    return <p className="mt-copy mt-dim">Add a numeric field or a rollup first — a goal needs a number to read.</p>
  }

  return (
    <Field k="Measure" as="div">
      <Words
        ariaLabel="What the goal measures"
        value={selected ? selected.id : ''}
        onChange={(id) => {
          const o = options.find((x) => x.id === id)
          if (o) onChange({ basis: o.basis, key: o.key, scale: o.scale, unit: o.unit })
        }}
        options={options.map((o) => ({ id: o.id, label: o.label }))}
      />
    </Field>
  )
}
