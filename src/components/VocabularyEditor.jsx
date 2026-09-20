import { useState } from 'react'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'

/**
 * A choice list's vocabulary — the fixed set of words a Choice list picks from
 * (also a choice-typed dataset column). Controlled: `value` is the string
 * array, `onChange(next)`.
 *
 * MULTITRACK: a run of rows on hairlines with the word itself as the row's
 * input, "Move up · Move down" as words in the left column and "Remove" as a
 * word at the right (Settings-Categories.dc.html's grammar without the tint),
 * then a bare add line. No chips, no icons, no drag handle — every move is a
 * button a keyboard can reach.
 */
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
  const rename = (i, t) => onChange(items.map((x, j) => (j === i ? t : x)))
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
            <div className="mt-ed-row" key={i}>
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
              <TextInput value={it} onChange={(t) => rename(i, t)} label={`Choice ${i + 1}`} maxLength={80} />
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
          label="Add a choice"
          placeholder="Add a choice, such as Run"
          maxLength={80}
        />
        <Btn variant="line" size="s" onClick={add} disabled={!text.trim()}>
          Add
        </Btn>
      </div>
    </div>
  )
}
