import { Plus, X, AlertTriangle } from 'lucide-react'
import { generateRkey } from '../utils/tid.js'
import { parseRollupExpr } from '../utils/analytics.js'

// Editor for a dataset's computed #rollup rows: { key, label, expr }. `expr` is a
// whitelisted arithmetic expression over the tracker's numeric field keys
// (e.g. `reps * weight`). We validate with the ONE shared parser from analytics.js
// (parseRollupExpr) — we never reimplement expression parsing, and no eval/new
// Function is used anywhere (CSP/PWA-safe). `rollups` is the array; `fieldKeys` are
// the currently-defined numeric field keys usable in expressions.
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
    <div className="stack" style={{ gap: 10 }}>
      {rows.map((r) => {
        const effectiveKey = (r.key || '').trim() || slug(r.label)
        const valid = isValidExpr(r.expr, fieldKeys)
        return (
          <div className="rollup-row" key={r.id}>
            <div className="row" style={{ gap: 8 }}>
              <input
                className="input grow"
                value={r.label}
                onChange={(e) => update(r.id, { label: e.target.value })}
                placeholder="Rollup name (e.g. Volume)"
                maxLength={80}
              />
              <button className="btn btn-icon btn-ghost" type="button" onClick={() => remove(r.id)} aria-label="Remove rollup">
                <X size={15} />
              </button>
            </div>
            <input
              className="input mono"
              value={r.expr}
              onChange={(e) => update(r.id, { expr: e.target.value })}
              placeholder="reps * weight"
              autoCapitalize="none"
              autoCorrect="off"
              spellCheck={false}
            />
            <div className="row" style={{ gap: 8, alignItems: 'center', flexWrap: 'wrap' }}>
              <span className="tiny muted mono">key: {effectiveKey || '—'}</span>
              {r.expr && !valid && (
                <span className="tiny danger-text row" style={{ gap: 4, alignItems: 'center' }}>
                  <AlertTriangle size={12} /> unknown field or bad expression
                </span>
              )}
            </div>
          </div>
        )
      })}
      {fieldKeys.length > 0 && (
        <p className="tiny muted mono" style={{ margin: 0 }}>
          fields: {fieldKeys.join(', ')}
        </p>
      )}
      <button className="btn" type="button" onClick={add} disabled={fieldKeys.length === 0}>
        <Plus size={16} /> Add rollup
      </button>
      <p className="tiny muted" style={{ margin: 0 }}>
        Combine numeric fields with + − × ÷ and parentheses. A rollup is chartable and can carry a goal.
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
