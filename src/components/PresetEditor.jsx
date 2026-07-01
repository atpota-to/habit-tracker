import { Plus, X } from 'lucide-react'
import Segmented from './Segmented.jsx'
import { generateRkey } from '../utils/tid.js'
import { toStored, fromStored } from '../utils/scale.js'

// Quick-log presets for numeric trackers. Rows hold the REAL (unscaled) value as
// a string while editing so changing the tracker's `scale` never corrupts them;
// scaled integers are produced only at save time via serializePresets().

export function emptyPreset() {
  return { id: generateRkey(), label: '', value: '', op: 'set' }
}

// stored lexicon presets (scaled ints) -> editable rows (real-number strings)
export function deserializePresets(presets, scale = 0) {
  return (presets || []).map((p) => ({
    id: p.id || generateRkey(),
    label: p.label || '',
    value: p.value == null ? '' : String(fromStored(p.value, scale)),
    op: p.op === 'add' ? 'add' : 'set',
    note: p.note,
  }))
}

// editable rows -> lexicon presets (scaled ints); drops rows with no value
export function serializePresets(rows, scale = 0) {
  const out = (rows || [])
    .filter((r) => String(r.value).trim() !== '' && Number.isFinite(Number(r.value)))
    .map((r) => {
      const p = { id: r.id || generateRkey(), value: toStored(Number(r.value), scale), op: r.op === 'add' ? 'add' : 'set' }
      if (r.label && r.label.trim()) p.label = r.label.trim()
      if (r.note && r.note.trim()) p.note = r.note.trim()
      return p
    })
  return out.length ? out : undefined
}

export default function PresetEditor({ presets, onChange, unit }) {
  const rows = presets || []
  const update = (id, patch) => onChange(rows.map((r) => (r.id === id ? { ...r, ...patch } : r)))
  const remove = (id) => onChange(rows.filter((r) => r.id !== id))
  const add = () => onChange([...rows, emptyPreset()])

  return (
    <div className="stack" style={{ gap: 8 }}>
      {rows.map((r) => (
        <div className="row preset-row" key={r.id} style={{ gap: 8, alignItems: 'flex-start' }}>
          <input
            className="input grow"
            value={r.label}
            onChange={(e) => update(r.id, { label: e.target.value })}
            placeholder="Label (e.g. Coffee)"
            maxLength={40}
          />
          <input
            className="input tnum"
            style={{ maxWidth: 96 }}
            type="number"
            inputMode="decimal"
            value={r.value}
            onChange={(e) => update(r.id, { value: e.target.value })}
            placeholder={unit || 'value'}
          />
          <Segmented
            value={r.op}
            onChange={(v) => update(r.id, { op: v })}
            options={[
              { value: 'set', label: 'Set' },
              { value: 'add', label: 'Add' },
            ]}
          />
          <button className="btn btn-icon btn-ghost" onClick={() => remove(r.id)} aria-label="Remove preset">
            <X size={15} />
          </button>
        </div>
      ))}
      <button className="btn" onClick={add} type="button">
        <Plus size={16} /> Add preset
      </button>
      <p className="tiny muted" style={{ marginTop: 2 }}>
        One-tap quick-log buttons shown on the FAB and detail view. “Set” overwrites today’s value; “Add” adds to it.
      </p>
    </div>
  )
}
