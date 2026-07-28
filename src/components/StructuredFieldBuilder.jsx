import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown } from 'lucide-react'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import VocabularyEditor from './VocabularyEditor.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Field, { TextField } from './grain/Field.jsx'
import OptionList from './grain/OptionList.jsx'
import Toggle from './grain/Toggle.jsx'
import { generateRkey } from '../utils/tid.js'

// Builder for a dataset's ordered schema — an array of #field draft rows. Each
// field carries a stable `key` (derived from the label, referenced by entries /
// rollups / goal bindings), a `type`, and per-type config (number/duration →
// unit+scale; rating → range; choice → vocabulary; text/toggle → none). Controlled:
// `fields` is the array; `onChange(next)`. `locked` (post-create, entries exist)
// blocks type changes and scale/range edits that would re-read stored values (R16).
//
// GRAIN: a column is a run of rows on hairlines, not a card. The type row IS the
// control — tapping it opens the type OptionList inline underneath, with each
// type's consequence spelled out. Nothing is nested behind a disclosure.
const FIELD_TYPES = [
  { value: 'number', label: 'Number', sub: 'A figure you can chart and add up' },
  { value: 'text', label: 'Text', sub: 'Free words — never charted' },
  { value: 'choice', label: 'Choice', sub: 'Pick one of a fixed set' },
  { value: 'rating', label: 'Rating', sub: 'A number inside a range' },
  { value: 'duration', label: 'Duration', sub: 'A length of time' },
  { value: 'toggle', label: 'Yes / No', sub: 'Counts as 1 or 0' },
]
const TYPE_LABEL = Object.fromEntries(FIELD_TYPES.map((t) => [t.value, t.label]))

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
  // Which column has its type list open. One at a time — the list is a row's
  // expansion, not a popup.
  const [typeOpen, setTypeOpen] = useState(null)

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
    <div className="g-stack">
      {rows.map((f, i) => {
        const effectiveKey = (f.key || '').trim() || slug(f.label)
        const open = typeOpen === f.id
        const numeric = f.type === 'number' || f.type === 'duration'
        return (
          <div className="g-stack" key={f.id}>
            <div className="g-inline">
              <input
                className="g-input g-grow"
                value={f.label}
                onChange={(e) => update(f.id, { label: e.target.value })}
                placeholder={`Column ${i + 1} (e.g. Weight)`}
                maxLength={80}
                aria-label={`Column ${i + 1} name`}
              />
              <Btn iconOnly variant="quiet" icon={<ChevronUp size={15} />} ariaLabel="Move up" disabled={i === 0} onClick={() => move(i, -1)} />
              <Btn
                iconOnly
                variant="quiet"
                icon={<ChevronDown size={15} />}
                ariaLabel="Move down"
                disabled={i === rows.length - 1}
                onClick={() => move(i, 1)}
              />
              <Btn iconOnly variant="quiet" icon={<X size={15} />} ariaLabel={`Remove ${f.label || `column ${i + 1}`}`} onClick={() => remove(f.id)} />
            </div>

            {/* Groups sit flush against each other (no `g-stack` gap here), so a
                group's dropped last hairline and the next group's top hairline
                read as one continuous line — and the type list expands directly
                beneath the row that opened it. */}
            <div>
              <Group>
                <Row
                  units={2}
                  label="Type"
                  value={TYPE_LABEL[f.type] || f.type}
                  sub={locked ? 'Locked — rows already use it' : undefined}
                  onPress={locked ? undefined : () => setTypeOpen(open ? null : f.id)}
                  disabled={locked}
                  aria-expanded={open}
                />
              </Group>
              {open && !locked && (
                <OptionList
                  ariaLabel={`Type for ${f.label || `column ${i + 1}`}`}
                  value={f.type}
                  onChange={(t) => {
                    update(f.id, { type: t })
                    setTypeOpen(null)
                  }}
                  options={FIELD_TYPES}
                />
              )}
              <Group>
                <Toggle
                  label="Required"
                  sub="A row can’t be saved without it"
                  checked={!!f.required}
                  onChange={(on) => update(f.id, { required: on })}
                  onLabel="Required"
                  offLabel="Optional"
                />
                <Row units={1} label="Key" value={effectiveKey || '—'} tone="quiet" />
              </Group>
            </div>

            {numeric && (
              <div className="g-cols">
                <TextField
                  label="Unit"
                  value={f.unit || ''}
                  onChange={(val) => update(f.id, { unit: val })}
                  placeholder={f.type === 'duration' ? 'min' : 'kg, reps…'}
                  hint="Optional"
                />
                <TextField
                  label="Decimals"
                  type="number"
                  inputMode="numeric"
                  min="0"
                  max="6"
                  value={String(Number.isFinite(f.scale) ? f.scale : 0)}
                  disabled={locked}
                  onChange={(val) => update(f.id, { scale: Math.max(0, Math.min(6, Math.floor(Number(val) || 0))) })}
                  hint={locked ? 'Locked — rows already use it' : '0 = whole numbers'}
                />
              </div>
            )}
            {f.type === 'rating' && (
              <Field label="Range">
                <RatingRangeEditor value={f.rating} onChange={(r) => update(f.id, { rating: r })} locked={locked} />
              </Field>
            )}
            {f.type === 'choice' && (
              <Field label="Choices">
                <VocabularyEditor value={f.vocabulary || []} onChange={(v) => update(f.id, { vocabulary: v })} />
              </Field>
            )}
          </div>
        )
      })}
      <Btn icon={<Plus size={16} />} onClick={add}>
        Add column
      </Btn>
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
