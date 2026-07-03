import { Plus, X, ChevronUp, ChevronDown } from 'lucide-react'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import VocabularyEditor from './VocabularyEditor.jsx'
import { generateRkey } from '../utils/tid.js'

// Builder for a dataset's ordered schema — an array of #field draft rows. Each
// field carries a stable `key` (derived from the label, referenced by entries /
// rollups / goal bindings), a `type`, and per-type config (number/duration →
// unit+scale; rating → range; choice → vocabulary; text/toggle → none). Controlled:
// `fields` is the array; `onChange(next)`. `locked` (post-create, entries exist)
// blocks type changes and scale/range edits that would re-read stored values (R16).
const FIELD_TYPES = [
  { value: 'number', label: 'Number' },
  { value: 'text', label: 'Text' },
  { value: 'choice', label: 'Choice' },
  { value: 'rating', label: 'Rating' },
  { value: 'duration', label: 'Duration' },
  { value: 'toggle', label: 'Yes / No' },
]

const slug = (s) =>
  (s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)

function newField() {
  return { id: generateRkey(), key: '', label: '', type: 'number', unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }
}

export default function StructuredFieldBuilder({ fields, onChange, locked = false }) {
  const rows = fields || []
  const update = (id, patch) => onChange(rows.map((f) => (f.id === id ? { ...f, ...patch } : f)))
  const remove = (id) => onChange(rows.filter((f) => f.id !== id))
  const add = () => onChange([...rows, newField()])
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= rows.length) return
    const next = rows.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    onChange(next)
  }

  return (
    <div className="stack" style={{ gap: 10 }}>
      {rows.map((f, i) => {
        const effectiveKey = (f.key || '').trim() || slug(f.label)
        return (
          <div className="field-row" key={f.id}>
            <div className="row" style={{ gap: 8, alignItems: 'center' }}>
              <input
                className="input grow"
                value={f.label}
                onChange={(e) => update(f.id, { label: e.target.value })}
                placeholder="Field name (e.g. Weight)"
                maxLength={80}
              />
              <div className="field-move-col">
                <button className="vocab-move" type="button" onClick={() => move(i, -1)} disabled={i === 0} aria-label="Move up">
                  <ChevronUp size={14} />
                </button>
                <button className="vocab-move" type="button" onClick={() => move(i, 1)} disabled={i === rows.length - 1} aria-label="Move down">
                  <ChevronDown size={14} />
                </button>
              </div>
              <button className="btn btn-icon btn-ghost" type="button" onClick={() => remove(f.id)} aria-label="Remove field">
                <X size={15} />
              </button>
            </div>
            <div className="row" style={{ gap: 8, alignItems: 'center' }}>
              <select className="input log-select grow" value={f.type} disabled={locked} onChange={(e) => update(f.id, { type: e.target.value })}>
                {FIELD_TYPES.map((t) => (
                  <option key={t.value} value={t.value}>
                    {t.label}
                  </option>
                ))}
              </select>
              <label className="row tiny muted" style={{ gap: 5, alignItems: 'center', whiteSpace: 'nowrap' }}>
                <input type="checkbox" checked={!!f.required} onChange={(e) => update(f.id, { required: e.target.checked })} />
                required
              </label>
            </div>

            {(f.type === 'number' || f.type === 'duration') && (
              <div className="row gap-16">
                <div className="field grow">
                  <label>Unit (optional)</label>
                  <input className="input" value={f.unit || ''} onChange={(e) => update(f.id, { unit: e.target.value })} placeholder={f.type === 'duration' ? 'min' : 'kg, reps…'} />
                </div>
                <div className="field grow">
                  <label>Decimals</label>
                  <input
                    className="input tnum"
                    type="number"
                    min="0"
                    max="6"
                    value={String(Number.isFinite(f.scale) ? f.scale : 0)}
                    disabled={locked}
                    onChange={(e) => update(f.id, { scale: Math.max(0, Math.min(6, Math.floor(Number(e.target.value) || 0))) })}
                  />
                </div>
              </div>
            )}
            {f.type === 'rating' && <RatingRangeEditor value={f.rating} onChange={(r) => update(f.id, { rating: r })} locked={locked} />}
            {f.type === 'choice' && <VocabularyEditor value={f.vocabulary || []} onChange={(v) => update(f.id, { vocabulary: v })} />}

            <span className="tiny muted mono">key: {effectiveKey || '—'}</span>
          </div>
        )
      })}
      <button className="btn" type="button" onClick={add}>
        <Plus size={16} /> Add field
      </button>
    </div>
  )
}

// Editable field rows → lexicon #field[]; drops rows with no label. Ensures unique
// keys (referenced by entries/rollups/goals).
export function serializeFields(rows) {
  const seen = new Set()
  const out = []
  for (const f of rows || []) {
    const label = (f.label || '').trim()
    if (!label) continue
    let key = (f.key || '').trim() || slug(label)
    if (!key) key = `f${out.length + 1}`
    let uniq = key
    let n = 2
    while (seen.has(uniq)) uniq = `${key}_${n++}`
    seen.add(uniq)
    const field = { key: uniq, label, type: f.type || 'number' }
    if (f.required) field.required = true
    if (f.type === 'number' || f.type === 'duration') {
      if ((f.unit || '').trim()) field.unit = f.unit.trim()
      field.scale = Math.max(0, Math.min(6, Math.floor(Number(f.scale) || 0)))
    }
    if (f.type === 'rating') {
      const min = Math.floor(Number(f.rating?.min))
      const max = Math.floor(Number(f.rating?.max))
      field.min = Number.isFinite(min) ? min : 1
      field.max = Number.isFinite(max) ? max : 5
      const labels = (f.rating?.labels || []).map((l) => (l || '').trim())
      if (labels.some((l) => l)) field.labels = labels
    }
    if (f.type === 'choice') {
      const vocab = (f.vocabulary || []).map((v) => (v || '').trim()).filter(Boolean)
      if (vocab.length) field.vocabulary = vocab
    }
    out.push(field)
  }
  return out
}

// Numeric field keys (usable in rollups / goal bindings): number/rating/duration/toggle.
export function numericFieldKeys(rows) {
  return serializeFields(rows)
    .filter((f) => ['number', 'rating', 'duration', 'toggle'].includes(f.type))
    .map((f) => f.key)
}
