import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown } from 'lucide-react'

// Controlled editor for a Choice vocabulary (string[]) — the fixed set of labels a
// Choice list (or a choice-typed dataset field) picks from. Add / remove / reorder.
// `value` is the string array; `onChange(nextArray)`.
export default function VocabularyEditor({ value, onChange }) {
  const items = value || []
  const [text, setText] = useState('')

  const add = () => {
    const t = text.trim()
    if (!t || items.includes(t)) {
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
          placeholder="Add a choice (e.g. Run)"
          maxLength={80}
        />
        <button className="btn" type="button" onClick={add} disabled={!text.trim()}>
          <Plus size={16} />
        </button>
      </div>
    </div>
  )
}
