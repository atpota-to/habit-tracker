import { Plus, X } from 'lucide-react'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import { generateRkey } from '../utils/tid.js'
import { parseRollupExpr } from '../utils/analytics.js'

// Editor for a dataset's computed #rollup rows: { key, label, expr }. `expr` is a
// whitelisted arithmetic expression over the tracker's numeric field keys
// (e.g. `reps * weight`). We validate with the ONE shared parser from analytics.js
// (parseRollupExpr) — we never reimplement expression parsing, and no eval/new
// Function is used anywhere (CSP/PWA-safe). `rollups` is the array; `fieldKeys` are
// the currently-defined numeric field keys usable in expressions.
//
// GRAIN: two bare inputs and two rows per rollup — the derived key and the
// expression's verdict both read as row values, and the verdict is the one thing
// here that earns the accent (it is derived).
const slug = (s) =>
  (s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)

// True when `expr` parses cleanly against the available field keys. parseRollupExpr
// may either throw or return a falsy AST on an invalid expression — handle both.
function isValidExpr(expr, fieldKeys) {
  if (!expr || !expr.trim()) return false
  try {
    return !!parseRollupExpr(expr, fieldKeys)
  } catch {
    return false
  }
}

export default function RollupEditor({ rollups, fieldKeys = [], onChange }) {
  const rows = rollups || []
  const update = (id, patch) => onChange(rows.map((r) => (r.id === id ? { ...r, ...patch } : r)))
  const remove = (id) => onChange(rows.filter((r) => r.id !== id))
  const add = () => onChange([...rows, { id: generateRkey(), key: '', label: '', expr: '' }])

  return (
    <div className="g-stack">
      {rows.map((r, i) => {
        const effectiveKey = (r.key || '').trim() || slug(r.label)
        const valid = isValidExpr(r.expr, fieldKeys)
        return (
          <div className="g-stack" key={r.id}>
            <div className="g-inline">
              <input
                className="g-input g-grow"
                value={r.label}
                onChange={(e) => update(r.id, { label: e.target.value })}
                placeholder={`Rollup ${i + 1} (e.g. Volume)`}
                maxLength={80}
                aria-label={`Rollup ${i + 1} name`}
              />
              <Btn iconOnly variant="quiet" icon={<X size={15} />} ariaLabel={`Remove ${r.label || `rollup ${i + 1}`}`} onClick={() => remove(r.id)} />
            </div>
            <input
              className="g-input"
              value={r.expr}
              onChange={(e) => update(r.id, { expr: e.target.value })}
              placeholder="reps * weight"
              aria-label={`Expression for ${r.label || `rollup ${i + 1}`}`}
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
            />
            <Group>
              <Row units={1} label="Key" value={effectiveKey || '—'} tone="quiet" />
              <Row
                units={1}
                label="Reads as"
                value={!r.expr ? 'Nothing yet' : valid ? 'A number, per row' : 'Unknown field or bad expression'}
                tone={!r.expr ? 'quiet' : valid ? 'accent' : 'ink'}
                className={r.expr && !valid ? 'g-neg' : undefined}
              />
            </Group>
          </div>
        )
      })}

      {fieldKeys.length > 0 && (
        <ChipStrip>
          {fieldKeys.map((k) => (
            <Chip key={k} ghost onClick={() => {
              const last = rows[rows.length - 1]
              if (!last) {
                onChange([...rows, { id: generateRkey(), key: '', label: '', expr: k }])
                return
              }
              update(last.id, { expr: `${last.expr ? `${last.expr} ` : ''}${k}` })
            }}>
              {k}
            </Chip>
          ))}
        </ChipStrip>
      )}

      <Btn icon={<Plus size={16} />} onClick={add} disabled={fieldKeys.length === 0}>
        Add rollup
      </Btn>
      <p className="g-lede">
        Combine numeric columns with + − × ÷ and parentheses. A rollup is chartable and can carry a goal.
        {fieldKeys.length === 0 ? ' Add a numeric column first.' : ''}
      </p>
    </div>
  )
}

// Editable rows → lexicon #rollup[]; drops rows with no valid expression.
export function serializeRollups(rows, fieldKeys = []) {
  const out = (rows || [])
    .map((r) => {
      const key = (r.key || '').trim() || slug(r.label)
      const expr = (r.expr || '').trim()
      return { key, label: (r.label || '').trim(), expr }
    })
    .filter((r) => r.key && r.expr && isValidExpr(r.expr, fieldKeys))
    .map((r) => {
      const o = { key: r.key, expr: r.expr }
      if (r.label) o.label = r.label
      return o
    })
  return out.length ? out : undefined
}
