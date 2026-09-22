import { useRef, useState } from 'react'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import AddRow from './mt/AddRow.jsx'

/**
 * A choice list's vocabulary — the fixed set of words a Choice list picks from
 * (also a choice-typed dataset column). Controlled: `value` is the string
 * array, `onChange(next)`.
 *
 * MULTITRACK: a bare head (`Choices`, with the word `Reorder` at its right),
 * then a run of rows on hairlines with the word itself as the row's input and
 * "Remove" as a word at the right, then `+ Add a choice` as the last row. The
 * rows read clean; `Reorder` turns the run into handles (press a row and drag
 * it up or down, or focus it and press an arrow key) and reads `Done` until
 * you leave.
 */

// The word is the row's own field, so it cannot be the row's key: a key that
// changed on every keystroke would remount the field under the caret. Each
// row gets a local id instead, which follows it through renames, moves and
// removes.
let seq = 0
const nextId = () => `v${++seq}`

export default function VocabularyEditor({ value, onChange }) {
  const items = value || []
  const [reordering, setReordering] = useState(false)

  const idsRef = useRef([])
  if (idsRef.current.length !== items.length) {
    // The parent replaced the array under us: keep the ids that still line up.
    idsRef.current = items.map((_, i) => idsRef.current[i] || nextId())
  }
  const ids = idsRef.current

  const add = (t) => {
    if (!t || items.includes(t)) return false
    idsRef.current = [...ids, nextId()]
    onChange([...items, t])
    return true
  }
  const rename = (i, t) => onChange(items.map((x, j) => (j === i ? t : x)))
  const remove = (i) => {
    idsRef.current = ids.filter((_, j) => j !== i)
    onChange(items.filter((_, j) => j !== i))
  }
  const move = (from, to) => {
    if (from === to || from < 0 || to < 0 || from >= items.length || to >= items.length) return
    const next = items.slice()
    const nextIds = ids.slice()
    next.splice(to, 0, next.splice(from, 1)[0])
    nextIds.splice(to, 0, nextIds.splice(from, 1)[0])
    idsRef.current = nextIds
    onChange(next)
  }

  return (
    <div className="mt-ed">
      <div className="mt-run-head">
        <span className="mt-caps--s">Choices</span>
        <ReorderWord on={reordering} onToggle={() => setReordering((v) => !v)} count={items.length} />
      </div>
      {items.length > 0 ? (
        <Reorder active={reordering} count={items.length} onMove={move} label="Choices" className="mt-group">
          {(rowProps) =>
            items.map((it, i) => (
              <div key={ids[i]} {...rowProps(i, it || `Choice ${i + 1}`)} className="mt-ed-row mt-ed-row--bare">
                <TextInput
                  value={it}
                  onChange={(t) => rename(i, t)}
                  label={`Choice ${i + 1}`}
                  maxLength={80}
                  readOnly={reordering}
                  tabIndex={reordering ? -1 : undefined}
                />
                {reordering ? null : (
                  <span className="mt-ed-acts">
                    <Btn variant="text" size="s" onClick={() => remove(i)} ariaLabel={`Remove ${it}`}>
                      Remove
                    </Btn>
                  </span>
                )}
              </div>
            ))
          }
        </Reorder>
      ) : null}
      <AddRow label="+ Add a choice" placeholder="Run" onAdd={add} maxLength={80} />
    </div>
  )
}
