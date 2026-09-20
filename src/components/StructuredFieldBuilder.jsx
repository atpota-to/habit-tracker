import { useState } from 'react'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import VocabularyEditor from './VocabularyEditor.jsx'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { Field, NumberInput, TextInput } from './mt/Field.jsx'
import { generateRkey } from '../utils/tid.js'

/**
 * A dataset's ordered schema — the columns one row records (and a game's round
 * fields, which are the same `#field` shape). Each column carries a stable
 * `key` derived from its name (entries, rollups and goal bindings all point at
 * it), a type, and per-type settings. Controlled: `fields` is the array,
 * `onChange(next)`.
 *
 * MULTITRACK (Settings-Fields.dc.html): a row per column — the move words, the
 * name with what it holds underneath, the type as a boxed narrow-caps tag, and
 * Edit. Editing opens IN PLACE under the row; nothing is behind a disclosure
 * or a popup.
 *
 * `locked` (post-create, rows already exist) freezes the type and the decimals
 * — both would re-read figures already written — and prints the word LOCKED
 * with the reason instead of hiding the control (rule 5).
 */
const FIELD_TYPES = [
  { id: 'number', label: 'Number', note: 'A figure you can chart and add up' },
  { id: 'text', label: 'Text', note: 'Free words — never charted' },
  { id: 'choice', label: 'Choice', note: 'One of a fixed set' },
  { id: 'rating', label: 'Rating', note: 'A number inside a range' },
  { id: 'duration', label: 'Duration', note: 'A length of time' },
  { id: 'toggle', label: 'Yes / No', note: 'Counts as 1 or 0' },
]
const TYPE_LABEL = Object.fromEntries(FIELD_TYPES.map((t) => [t.id, t.label]))
const TYPE_NOTE = Object.fromEntries(FIELD_TYPES.map((t) => [t.id, t.note]))

const slug = (s) =>
  (s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)

const stepWord = (scale) => String(1 / 10 ** (Math.max(0, Math.min(6, Number(scale) || 0))))

function newField() {
  return {
    id: generateRkey(),
    key: '',
    label: '',
    type: 'number',
    unit: '',
    scale: 0,
    rating: { min: 1, max: 5, labels: [] },
    vocabulary: [],
    required: false,
  }
}

/** The dim line under a column's name: what it actually holds. */
function detailOf(f) {
  const bits = []
  if (f.type === 'number' || f.type === 'duration') {
    if ((f.unit || '').trim()) bits.push(f.unit.trim())
    bits.push(`step ${stepWord(f.scale)}`)
  } else if (f.type === 'rating') {
    bits.push(`${f.rating?.min ?? 1} to ${f.rating?.max ?? 5}`)
  } else if (f.type === 'choice') {
    const n = (f.vocabulary || []).filter(Boolean).length
    bits.push(n ? `${n} choice${n === 1 ? '' : 's'}` : 'no choices yet')
  } else {
    bits.push(TYPE_NOTE[f.type] || '')
  }
  bits.push(f.required ? 'required' : 'optional')
  return bits.filter(Boolean).join(' · ')
}

export default function StructuredFieldBuilder({ fields, onChange, locked = false }) {
  const rows = fields || []
  // One column is open at a time: the editor is the row's expansion, not a
  // popup, so two of them open would break the run of hairlines.
  const [openId, setOpenId] = useState(null)

  const update = (id, patch) => onChange(rows.map((f) => (f.id === id ? { ...f, ...patch } : f)))
  const remove = (id) => {
    onChange(rows.filter((f) => f.id !== id))
    if (openId === id) setOpenId(null)
  }
  const add = () => {
    const f = newField()
    onChange([...rows, f])
    setOpenId(f.id)
  }
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= rows.length) return
    const next = rows.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    onChange(next)
  }

  return (
    <div className="mt-ed">
      {rows.length > 0 ? (
        <div className="mt-group">
          {rows.map((f, i) => {
            const open = openId === f.id
            const name = (f.label || '').trim() || `Column ${i + 1}`
            const key = (f.key || '').trim() || slug(f.label)
            const numeric = f.type === 'number' || f.type === 'duration'
            // A preset's default columns arrive without an `id` and are
            // hydrated one tick later (GameInputConfig), so the key falls back
            // to the position rather than rendering a run of undefined keys.
            return (
              <div key={f.id || `col-${i}`}>
                <div className="mt-ed-row mt-ed-row--field">
                  <span className="mt-ed-move">
                    <button type="button" className="mt-word" disabled={i === 0} onClick={() => move(i, -1)} aria-label={`Move ${name} up`}>
                      Up
                    </button>
                    <button
                      type="button"
                      className="mt-word"
                      disabled={i === rows.length - 1}
                      onClick={() => move(i, 1)}
                      aria-label={`Move ${name} down`}
                    >
                      Down
                    </button>
                  </span>
                  <span className="mt-ed-name">
                    <span className="mt-ed-n">{name}</span>
                    <span className="mt-ed-s">{detailOf(f)}</span>
                  </span>
                  <span className="mt-ed-tag">{TYPE_LABEL[f.type] || f.type}</span>
                  <span className="mt-ed-acts">
                    <Btn variant="text" size="s" onClick={() => setOpenId(open ? null : f.id)} aria-expanded={open} ariaLabel={`Edit ${name}`}>
                      {open ? 'Done' : 'Edit'}
                    </Btn>
                  </span>
                </div>

                {open ? (
                  <div className="mt-ed-x">
                    <Field k="Name">
                      <TextInput
                        value={f.label}
                        onChange={(v) => update(f.id, { label: v })}
                        label={`Column ${i + 1} name`}
                        placeholder="Weight"
                        maxLength={80}
                      />
                    </Field>

                    {locked ? (
                      <Group>
                        <Row
                          k="Type"
                          v={TYPE_LABEL[f.type] || f.type}
                          lock
                          note="Rows already use this column, and re-typing it would re-read what they hold."
                        />
                      </Group>
                    ) : (
                      <Field k="Type" as="div" top note={TYPE_NOTE[f.type]}>
                        <Words
                          ariaLabel={`Type of ${name}`}
                          value={f.type}
                          onChange={(t) => update(f.id, { type: t })}
                          options={FIELD_TYPES}
                        />
                      </Field>
                    )}

                    <Field k="Required" as="div" note="A row cannot be saved without it.">
                      <Words
                        ariaLabel={`Is ${name} required`}
                        value={f.required ? 'yes' : 'no'}
                        onChange={(v) => update(f.id, { required: v === 'yes' })}
                        options={[
                          { id: 'no', label: 'Optional' },
                          { id: 'yes', label: 'Required' },
                        ]}
                      />
                    </Field>

                    {numeric ? (
                      <>
                        <Field k="Unit">
                          <TextInput
                            value={f.unit || ''}
                            onChange={(v) => update(f.id, { unit: v })}
                            label={`Unit of ${name}`}
                            placeholder={f.type === 'duration' ? 'min' : 'kg, reps…'}
                            maxLength={16}
                          />
                        </Field>
                        {locked ? (
                          <Group>
                            <Row
                              k="Step"
                              v={stepWord(f.scale)}
                              lock
                              note="Rows already use these decimals; changing them would re-read every figure in this column."
                            />
                          </Group>
                        ) : (
                          <Field k="Step" as="div" note="Figures in this column snap to this.">
                            <Words
                              ariaLabel={`Step of ${name}`}
                              value={String(Number(f.scale) || 0)}
                              onChange={(v) => update(f.id, { scale: Math.max(0, Math.min(6, Math.floor(Number(v) || 0))) })}
                              options={[
                                { id: '0', label: '1' },
                                { id: '1', label: '0.1' },
                                { id: '2', label: '0.01' },
                                { id: '3', label: '0.001' },
                              ]}
                            />
                          </Field>
                        )}
                      </>
                    ) : null}

                    {f.type === 'rating' ? (
                      <div className="mt-ed-block">
                        <div className="mt-caps--s mt-mb-1">Range</div>
                        <RatingRangeEditor value={f.rating} onChange={(r) => update(f.id, { rating: r })} locked={locked} />
                      </div>
                    ) : null}

                    {f.type === 'choice' ? (
                      <div className="mt-ed-block">
                        <div className="mt-caps--s mt-mb-1">Choices</div>
                        <VocabularyEditor value={f.vocabulary || []} onChange={(v) => update(f.id, { vocabulary: v })} />
                      </div>
                    ) : null}

                    <Group>
                      <Row k="Key" v={key || '—'} t="in the record" />
                    </Group>

                    <div className="mt-ed-add">
                      <Btn variant="text" size="s" onClick={() => remove(f.id)} ariaLabel={`Remove ${name}`}>
                        Remove this column
                      </Btn>
                    </div>
                  </div>
                ) : null}
              </div>
            )
          })}
        </div>
      ) : null}
      <div className="mt-ed-add">
        <Btn variant="line" size="s" onClick={add}>
          Add a column
        </Btn>
      </div>
    </div>
  )
}

/** Editable rows → lexicon `#field[]`; unnamed rows are dropped and keys are
 *  made unique, because entries, rollups and goals all point at the key. */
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

/** The keys a rollup or a goal can bind to: number / rating / duration / toggle. */
export function numericFieldKeys(rows) {
  return serializeFields(rows)
    .filter((f) => ['number', 'rating', 'duration', 'toggle'].includes(f.type))
    .map((f) => f.key)
}
