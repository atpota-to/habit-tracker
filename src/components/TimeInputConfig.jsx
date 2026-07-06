import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown } from 'lucide-react'

// Controlled editor for a Time tracker's categories (string[]) — the buckets a
// session can be filed under when the clock starts. VocabularyEditor's twin
// (same .vocab-* styles, add / remove / reorder) with category wording; also
// reused post-create by TimeConfigSettings.
// Lexicon caps for to.atpota.tracker.time `categories`: at most 64 buckets, each
// ≤ 40 graphemes (clamped by code point — matches the maxGraphemes limit and,
// well under, the 80-byte one). Enforced here so a nonconforming record is never
// written (the input's maxLength counts UTF-16 units, which isn't the same bound).
const MAX_CATEGORIES = 64
const clampLabel = (s) => Array.from(s).slice(0, 40).join('')

export function CategoryEditor({ value, onChange }) {
  const items = value || []
  const [text, setText] = useState('')
  const full = items.length >= MAX_CATEGORIES

  const add = () => {
    const t = clampLabel(text.trim())
    if (!t || items.includes(t) || full) {
      setText('')
      return
    }
    onChange([...items, t])
    setText('')
  }
  const remove = (i) => onChange(items.filter((_, j) => j !== i))
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= items.length) return
    const next = items.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    onChange(next)
  }

  return (
    <div className="stack" style={{ gap: 8 }}>
      {items.length > 0 && (
        <div className="vocab-list">
          {items.map((it, i) => (
            <div className="vocab-chip" key={`${it}-${i}`}>
              <span className="grow">{it}</span>
              <button className="vocab-move" type="button" onClick={() => move(i, -1)} disabled={i === 0} aria-label="Move up">
                <ChevronUp size={14} />
              </button>
              <button className="vocab-move" type="button" onClick={() => move(i, 1)} disabled={i === items.length - 1} aria-label="Move down">
                <ChevronDown size={14} />
              </button>
              <button className="vocab-move" type="button" onClick={() => remove(i)} aria-label={`Remove ${it}`}>
                <X size={14} />
              </button>
            </div>
          ))}
        </div>
      )}
      <div className="row" style={{ gap: 8 }}>
        <input
          className="input grow"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), add())}
          placeholder={full ? 'Category limit reached' : 'Add a category (e.g. Deep work)'}
          maxLength={80}
          disabled={full}
        />
        <button className="btn" type="button" onClick={add} disabled={!text.trim() || full}>
          <Plus size={16} />
        </button>
      </div>
    </div>
  )
}

// Step-2 config fragment for a Time (stopwatch) tracker. Categories are the
// only knob — optional buckets picked when the clock starts. Writes into the
// draft `config` bag via `patch(partial)`, like ListInputConfig.
export default function TimeInputConfig({ config, patch }) {
  return (
    <div className="field">
      <label>Categories (optional)</label>
      <CategoryEditor value={config.categories || []} onChange={(v) => patch({ categories: v })} />
      <p className="tiny muted" style={{ marginTop: 6 }}>
        Buckets for your sessions — pick one when you start the clock (“Deep work”, “Reading”). Leave empty to just track time.
      </p>
    </div>
  )
}
