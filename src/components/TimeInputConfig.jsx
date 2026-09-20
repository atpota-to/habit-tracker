import { useState } from 'react'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
import { TINTS, labelOf } from '../utils/labels.js'

/**
 * A time track's categories — the buckets a session is filed under.
 *
 * Lexicon caps for `to.atpota.tracker.time#categories`: at most 64 buckets,
 * each ≤ 40 graphemes (clamped by code point here, so a nonconforming record
 * is never written — the input's maxLength counts UTF-16 units, which is not
 * the same bound).
 *
 * MULTITRACK (Settings-Categories.dc.html): a row per category — the move
 * words, the tint square (each category is an opacity of the track's own tape
 * label, never a second palette), the name as the row's input, and Remove.
 * Six tints exist; past that they repeat, and the add line says so.
 *
 * @param {string[]} value @param {Function} onChange
 * @param {string} [color]  the track's tape label, so the tints are its own
 */
const MAX_CATEGORIES = 64
const TINT_LIMIT = TINTS.length
const clampLabel = (s) => Array.from(s).slice(0, 40).join('')

export function CategoryEditor({ value, onChange, color = null }) {
  const items = value || []
  const [text, setText] = useState('')
  const full = items.length >= MAX_CATEGORIES
  const lab = labelOf(color) || 'grey'

  const add = () => {
    const t = clampLabel(text.trim())
    if (!t || items.includes(t) || full) {
      setText('')
      return
    }
    onChange([...items, t])
    setText('')
  }
  const rename = (i, t) => onChange(items.map((x, j) => (j === i ? clampLabel(t) : x)))
  const remove = (i) => onChange(items.filter((_, j) => j !== i))
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= items.length) return
    const next = items.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    onChange(next)
  }

  return (
    <div className="mt-ed">
      {items.length > 0 ? (
        <div className="mt-group">
          {items.map((it, i) => (
            <div className="mt-ed-row mt-ed-row--tint" key={i}>
              <span className="mt-ed-move">
                <button type="button" className="mt-word" disabled={i === 0} onClick={() => move(i, -1)} aria-label={`Move ${it} up`}>
                  Up
                </button>
                <button
                  type="button"
                  className="mt-word"
                  disabled={i === items.length - 1}
                  onClick={() => move(i, 1)}
                  aria-label={`Move ${it} down`}
                >
                  Down
                </button>
              </span>
              <span
                className="mt-ed-tint"
                data-label={lab}
                style={{ '--mt-tint': TINTS[Math.min(i, TINT_LIMIT - 1)] }}
                aria-hidden="true"
              />
              <TextInput value={it} onChange={(t) => rename(i, t)} label={`Category ${i + 1}`} maxLength={80} />
              <span className="mt-ed-acts">
                <Btn variant="text" size="s" onClick={() => remove(i)} ariaLabel={`Remove ${it}`}>
                  Remove
                </Btn>
              </span>
            </div>
          ))}
        </div>
      ) : null}
      <div className="mt-ed-add">
        <TextInput
          value={text}
          onChange={setText}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault()
              add()
            }
          }}
          label="Add a category"
          placeholder={full ? 'Category limit reached' : 'Add a category, such as Deep work'}
          maxLength={80}
          disabled={full}
        />
        <Btn variant="line" size="s" onClick={add} disabled={!text.trim() || full}>
          Add
        </Btn>
      </div>
      {items.length ? (
        <p className="mt-note">
          {items.length > TINT_LIMIT
            ? `Up to ${TINT_LIMIT} tints — after that they repeat, and the lane tells them apart by name.`
            : 'Removing a category keeps its sessions; they read as uncategorised in the lane’s plain tint.'}
        </p>
      ) : null}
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
      <div className="mt-caps--s mt-mb-1">Categories</div>
      <CategoryEditor value={config.categories || []} onChange={(v) => patch({ categories: v })} color={color} />
      <p className="mt-note">
        Every session is filed under one — pick it when you start the clock. Leave it empty to just track time.
      </p>
    </div>
  )
}
