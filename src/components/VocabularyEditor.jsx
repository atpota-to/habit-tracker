import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown } from 'lucide-react'
import Btn from './grain/Btn.jsx'
import { Group } from './grain/Row.jsx'

// Controlled editor for a Choice vocabulary (string[]) — the fixed set of labels a
// Choice list (or a choice-typed dataset field) picks from. Add / remove / reorder.
// `value` is the string array; `onChange(nextArray)`.
//
// GRAIN: one 2u row per choice (the row IS the item), a hairline group, and a
// bare add row underneath. No chips-in-a-box, no radius, no fill.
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
    <>
      {items.length > 0 && (
        <Group>
          {items.map((it, i) => (
            <div className="g-u2" key={`${it}-${i}`}>
              <div className="g-row g-row--pe">
                <span className="g-k g-trunc">
                  <b>{it}</b>
                </span>
                {/* Flush-packed — a 15px glyph in a 44px target already carries
                    its own air; gapped marks read as strewn (§C.1). */}
                <span className="g-inline" style={{ gap: 0 }}>
                  <Btn iconOnly variant="quiet" icon={<ChevronUp size={15} />} ariaLabel="Move up" disabled={i === 0} onClick={() => move(i, -1)} />
                  <Btn
                    iconOnly
                    variant="quiet"
                    icon={<ChevronDown size={15} />}
                    ariaLabel="Move down"
                    disabled={i === items.length - 1}
                    onClick={() => move(i, 1)}
                  />
                  <Btn iconOnly variant="quiet" icon={<X size={15} />} ariaLabel={`Remove ${it}`} onClick={() => remove(i)} />
                </span>
              </div>
            </div>
          ))}
        </Group>
      )}
      <div className="g-inline g-mt-3">
        <input
          className="g-input g-grow"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), add())}
          placeholder="Add a choice (e.g. Run)"
          maxLength={80}
          aria-label="Add a choice"
        />
        {/* Squared up to 2u — the §B.6 rule only fires inside a form/sheet
            foot, and a 44px mark beside a 56px input mismatches by 12px. */}
        <Btn
          iconOnly
          icon={<Plus size={16} />}
          ariaLabel="Add choice"
          onClick={add}
          disabled={!text.trim()}
          style={{ width: 'calc(var(--u) * 2)', height: 'calc(var(--u) * 2)' }}
        />
      </div>
    </>
  )
}
