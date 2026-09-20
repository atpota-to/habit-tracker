import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { NumberInput, TextInput } from './mt/Field.jsx'
import { generateRkey } from '../utils/tid.js'
import { fromStored, toStored } from '../utils/scale.js'

/**
 * A number track's quick figures — the one-tap values the Mark sheet offers.
 *
 * Rows hold the REAL (unscaled) value as a STRING while editing, so changing
 * the track's `scale` never corrupts a half-typed figure; scaled integers are
 * produced only by `serializePresets()` at save time.
 *
 * MULTITRACK: a row per figure — its name, its number, and whether it Sets the
 * day or Adds to it as two words (never a chip, never a switch) — then a bare
 * "Add a figure" line.
 */

export function emptyPreset() {
  return { id: generateRkey(), label: '', value: '', op: 'set' }
}

/** stored lexicon presets (scaled ints) → editable rows (real-number strings) */
export function deserializePresets(presets, scale = 0) {
  return (presets || []).map((p) => ({
    id: p.id || generateRkey(),
    label: p.label || '',
    value: p.value == null ? '' : String(fromStored(p.value, scale)),
    op: p.op === 'add' ? 'add' : 'set',
    note: p.note,
  }))
}

/** editable rows → lexicon presets (scaled ints); drops rows with no value */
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

const OPS = [
  { id: 'set', label: 'Set' },
  { id: 'add', label: 'Add' },
]

export default function PresetEditor({ presets, onChange, unit }) {
  const rows = presets || []
  const update = (id, patch) => onChange(rows.map((r) => (r.id === id ? { ...r, ...patch } : r)))
  const remove = (id) => onChange(rows.filter((r) => r.id !== id))
  const add = () => onChange([...rows, emptyPreset()])

  return (
    <div className="mt-ed">
      {rows.length > 0 ? (
        <div className="mt-group">
          {rows.map((r, i) => (
            <div className="mt-ed-row mt-ed-row--preset" key={r.id}>
              <TextInput
                value={r.label}
                onChange={(v) => update(r.id, { label: v })}
                label={`Figure ${i + 1} name`}
                placeholder="Name, such as Coffee"
                maxLength={40}
              />
              <NumberInput
                value={r.value}
                onChange={(v) => update(r.id, { value: v })}
                label={unit ? `Figure ${i + 1} in ${unit}` : `Figure ${i + 1}`}
                placeholder={unit || 'figure'}
                className="mt-ed-num"
              />
              <Words
                value={r.op}
                onChange={(op) => update(r.id, { op })}
                options={OPS}
                ariaLabel={`How ${r.label || `figure ${i + 1}`} logs`}
              />
              <span className="mt-ed-acts">
                <Btn variant="text" size="s" onClick={() => remove(r.id)} ariaLabel={`Remove ${r.label || `figure ${i + 1}`}`}>
                  Remove
                </Btn>
              </span>
            </div>
          ))}
        </div>
      ) : null}
      <div className="mt-ed-add">
        <Btn variant="line" size="s" onClick={add}>
          Add a figure
        </Btn>
      </div>
      <p className="mt-note">One tap on the Mark sheet. “Set” replaces the day’s figure; “Add” stacks onto it.</p>
    </div>
  )
}
