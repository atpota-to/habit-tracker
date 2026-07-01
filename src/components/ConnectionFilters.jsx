import { useState } from 'react'
import { Plus, X, Sparkles } from 'lucide-react'
import { FILTER_OPS } from '../utils/connection.js'
import { fetchSampleFields } from '../state/trackerStore.js'

const needsValue = (op) => FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true

// Visual condition builder for a connection's `filters`. Each row is one AND-ed
// condition (path · operator · value). "Suggest fields" reads a sample of the
// collection's records and lists the dot-paths found, so the user can tap a real
// field (e.g. embed.$type, langs) instead of guessing — then only records that
// satisfy every condition count toward the tracker.
export default function ConnectionFilters({ collection, filters = [], onChange }) {
  const [fields, setFields] = useState(null) // null = not loaded yet
  const [loading, setLoading] = useState(false)

  const setRow = (i, p) => onChange(filters.map((r, j) => (j === i ? { ...r, ...p } : r)))
  const addRow = (path = '') => onChange([...(filters || []), { path, op: 'eq', equals: '' }])
  const removeRow = (i) => onChange(filters.filter((_, j) => j !== i))

  const loadFields = async () => {
    if (!collection) return
    setLoading(true)
    try {
      const res = await fetchSampleFields(collection)
      setFields(res.fields || [])
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="stack" style={{ gap: 8 }}>
      {filters.length > 0 && (
        <div className="stack" style={{ gap: 6 }}>
          {filters.map((f, i) => (
            <div className="cond-row" key={i}>
              <input
                className="input cond-path"
                value={f.path || ''}
                onChange={(e) => setRow(i, { path: e.target.value.trim() })}
                placeholder="field path"
                autoCapitalize="none"
                autoCorrect="off"
                spellCheck={false}
              />
              <select className="select cond-op" value={f.op || 'eq'} onChange={(e) => setRow(i, { op: e.target.value })}>
                {FILTER_OPS.map((o) => (
                  <option key={o.op} value={o.op}>
                    {o.label}
                  </option>
                ))}
              </select>
              {needsValue(f.op || 'eq') && (
                <input className="input cond-val" value={f.equals || ''} onChange={(e) => setRow(i, { equals: e.target.value })} placeholder="value" />
              )}
              <button className="btn btn-icon btn-ghost cond-x" onClick={() => removeRow(i)} aria-label="Remove condition" type="button">
                <X size={15} />
              </button>
            </div>
          ))}
        </div>
      )}

      <div className="row wrap" style={{ gap: 8 }}>
        <button className="chip chip-ghost" type="button" onClick={() => addRow()}>
          <Plus size={13} /> Add condition
        </button>
        {collection && (
          <button className="chip chip-ghost" type="button" onClick={loadFields} disabled={loading}>
            <Sparkles size={13} /> {loading ? 'Reading…' : fields ? 'Refresh fields' : 'Suggest fields'}
          </button>
        )}
      </div>

      {fields && fields.length > 0 && (
        <div className="cond-fields">
          <div className="tiny muted" style={{ marginBottom: 5 }}>Fields in a sample record — tap to add a condition:</div>
          <div className="row wrap" style={{ gap: 6 }}>
            {fields.map((f) => (
              <button key={f.path} type="button" className="cond-field-chip" onClick={() => addRow(f.path)} title={f.preview ? `e.g. ${f.preview}` : f.path}>
                <span className="cond-field-path truncate">{f.path}</span>
                {f.preview !== '' && f.preview != null && <span className="cond-field-val truncate">{f.preview}</span>}
              </button>
            ))}
          </div>
        </div>
      )}
      {fields && fields.length === 0 && !loading && (
        <div className="tiny muted">No fields found — the collection may be empty, or reads aren’t available right now.</div>
      )}
    </div>
  )
}
