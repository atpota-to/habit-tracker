import { Plus, X } from 'lucide-react'
import Btn from './grain/Btn.jsx'
import Chip from './grain/Chip.jsx'
import { Group } from './grain/Row.jsx'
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

// GRAIN: one 2u row per preset — name, value, and the op as a word you tap to
// flip (Set ⇄ Add). No stepper, no select, no card.
export default function PresetEditor({ presets, onChange, unit }) {
  const rows = presets || []
  const update = (id, patch) => onChange(rows.map((r) => (r.id === id ? { ...r, ...patch } : r)))
  const remove = (id) => onChange(rows.filter((r) => r.id !== id))
  const add = () => onChange([...rows, emptyPreset()])

  return (
    <>
      {rows.length > 0 && (
        <Group>
          {rows.map((r) => (
            <div className="g-u2" key={r.id}>
              <div className="g-row g-row--pe" style={{ gap: 'var(--sp-3)' }}>
                <input
                  className="g-input g-grow"
                  value={r.label}
                  onChange={(e) => update(r.id, { label: e.target.value })}
                  placeholder="Name (e.g. Coffee)"
                  maxLength={40}
                  aria-label="Preset name"
                />
                <input
                  className="g-input g-num"
                  style={{ width: 'calc(var(--u) * 3)', flex: 'none' }}
                  type="number"
                  inputMode="decimal"
                  value={r.value}
                  onChange={(e) => update(r.id, { value: e.target.value })}
                  placeholder={unit || 'value'}
                  aria-label={unit ? `Preset value in ${unit}` : 'Preset value'}
                />
                <Chip
                  selected={r.op === 'add'}
                  onClick={() => update(r.id, { op: r.op === 'add' ? 'set' : 'add' })}
                  ariaLabel={r.op === 'add' ? 'Adds to today’s value — tap to set instead' : 'Sets today’s value — tap to add instead'}
                >
                  {r.op === 'add' ? 'Add' : 'Set'}
                </Chip>
                <Btn iconOnly variant="quiet" icon={<X size={15} />} ariaLabel="Remove preset" onClick={() => remove(r.id)} />
              </div>
            </div>
          ))}
        </Group>
      )}
      <div className="g-mt-3">
        <Btn icon={<Plus size={16} />} onClick={add}>
          Add preset
        </Btn>
      </div>
      <p className="g-field-hint">One-tap buttons on Quick Log and the detail view. “Set” overwrites today’s value; “Add” adds to it.</p>
    </>
  )
}
