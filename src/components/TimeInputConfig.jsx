import { useRef, useState } from 'react'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import AddRow from './mt/AddRow.jsx'
import { TINTS, labelOf } from '../utils/labels.js'

/**
 * A time track's categories — the buckets a session is filed under.
 *
 * Lexicon caps for `to.atpota.tracker.time#categories`: at most 64 buckets,
 * each ≤ 40 graphemes (clamped by code point here, so a nonconforming record
 * is never written — the input's maxLength counts UTF-16 units, which is not
 * the same bound).
 *
 * MULTITRACK (Settings-Categories.dc.html): a row per category — the tint
 * square (each category is an opacity of the track's own tape label, never a
 * second palette), the name as the row's input, and Remove. The order is
 * the `Reorder` word over the run (mt/Reorder.jsx: press a row and drag it);
 * adding is the `+ Add a category` row at its foot (mt/AddRow.jsx). Six
 * tints exist; past that they repeat.
 *
 * @param {string[]} value @param {Function} onChange
 * @param {string} [color]  the track's tape label, so the tints are its own
 */
const MAX_CATEGORIES = 64
const TINT_LIMIT = TINTS.length
const clampLabel = (s) => Array.from(s).slice(0, 40).join('')

let seq = 0

export function CategoryEditor({ value, onChange, color = null }) {
  const items = value || []
  const full = items.length >= MAX_CATEGORIES
  const lab = labelOf(color) || 'grey'
  const [reordering, setReordering] = useState(false)

  // The value is a plain string array (the draft's), so the rows keep an
  // identity of their own here: the element follows the row it names when
  // it moves, and a half-typed rename never collides with a neighbour's key.
  const ids = useRef([])
  while (ids.current.length < items.length) ids.current.push(`k${++seq}`)
  if (ids.current.length > items.length) ids.current.length = items.length

  const add = (text) => {
    const t = clampLabel(text.trim())
    if (!t || items.includes(t) || full) return false
    onChange([...items, t])
    return true
  }
  const rename = (i, t) => onChange(items.map((x, j) => (j === i ? clampLabel(t) : x)))
  const remove = (i) => {
    ids.current.splice(i, 1)
    onChange(items.filter((_, j) => j !== i))
  }
  const move = (from, to) => {
    const next = items.slice()
    const [it] = next.splice(from, 1)
    next.splice(to, 0, it)
    const [id] = ids.current.splice(from, 1)
    ids.current.splice(to, 0, id)
    onChange(next)
  }

  return (
    <div className="mt-ed">
      <div className="mt-run-head">
        <span className="mt-caps--s">Categories</span>
        <ReorderWord on={reordering} onToggle={() => setReordering((v) => !v)} count={items.length} />
      </div>
      <Reorder active={reordering} count={items.length} onMove={move} label="Categories" className="mt-group">
        {(rowProps) => (
          <>
            {items.map((it, i) => (
              <div className="mt-ed-row mt-ed-row--tint" key={ids.current[i]} {...rowProps(i, it || `Category ${i + 1}`)}>
                <span
                  className="mt-ed-tint"
                  data-label={lab}
                  style={{ '--mt-tint': TINTS[Math.min(i, TINT_LIMIT - 1)] }}
                  aria-hidden="true"
                />
                <TextInput value={it} onChange={(t) => rename(i, t)} label={`Category ${i + 1}`} maxLength={80} />
                <span className="mt-ed-acts">
                  {reordering ? null : (
                    <Btn variant="text" size="s" onClick={() => remove(i)} ariaLabel={`Remove ${it}`}>
                      Remove
                    </Btn>
                  )}
                </span>
              </div>
            ))}
            {reordering ? null : (
              <AddRow
                label="+ Add a category"
                placeholder="Deep work"
                onAdd={add}
                maxLength={80}
                disabled={full}
                full={`${MAX_CATEGORIES} is the most`}
              />
            )}
          </>
        )}
      </Reorder>
    </div>
  )
}

/**
 * The time fragment of step 2: categories are the only thing a clock carries.
 * Writes into the draft `config` bag through `patch(partial)`.
 */
export default function TimeInputConfig({ config, patch, color = null }) {
  return (
    <div className="mt-ed-block">
      <CategoryEditor value={config.categories || []} onChange={(v) => patch({ categories: v })} color={color} />
      <p className="mt-note">Optional. Leave it empty to just track time.</p>
    </div>
  )
}
