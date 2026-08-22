import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown } from 'lucide-react'
import Btn from './grain/Btn.jsx'
import Field from './grain/Field.jsx'
import { Group } from './grain/Row.jsx'

// Controlled editor for a Time tracker's categories (string[]) — the buckets a
// session can be filed under when the clock starts. VocabularyEditor's twin
// (add / remove / reorder) with category wording; also reused post-create by
// TimeConfigSettings.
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
          placeholder={full ? 'Category limit reached' : 'Add a category (e.g. Deep work)'}
          maxLength={80}
          disabled={full}
          aria-label="Add a category"
        />
        {/* Squared up to 2u — the §B.6 rule only fires inside a form/sheet
            foot, and a 44px mark beside a 56px input mismatches by 12px. */}
        <Btn
          iconOnly
          icon={<Plus size={16} />}
          ariaLabel="Add category"
          onClick={add}
          disabled={!text.trim() || full}
          style={{ width: 'calc(var(--u) * 2)', height: 'calc(var(--u) * 2)' }}
        />
      </div>
    </>
  )
}

// Config fragment for a Time (stopwatch) tracker. Categories are the only knob —
// optional buckets picked when the clock starts. Writes into the draft `config`
// bag via `patch(partial)`, like ListInputConfig.
export default function TimeInputConfig({ config, patch }) {
  return (
    <Field
      label="Categories"
      hint="Buckets for your sessions — pick one when you start the clock (“Deep work”, “Reading”). Leave empty to just track time."
    >
      <CategoryEditor value={config.categories || []} onChange={(v) => patch({ categories: v })} />
    </Field>
  )
}
