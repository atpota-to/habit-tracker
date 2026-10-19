// A list of words to add to and take from: a time tracker's categories, a
// choice list's words, a form column's choices. Chips with a remove button
// (Chip's editable form, D8), then a field and Add. Removing a chip moves
// focus to the next chip's remove button, else to the field.
import { useId, useRef, useState } from 'react'
import { Button, Chip, Field, FieldLabel, Icons } from '../../../ui'
import { addCategory, clampCategory } from '../../../utils/trackerDraft.js'
import s from './Form.module.css'

/**
 * @param {{ label: string, words: string[], onChange: (words: string[]) => void,
 *   addLabel: string, placeholder?: string | string[], hint?: string, outline?: boolean }} props
 *   placeholder: an example, or examples to try in turn (the first one not
 *   already in the list, so it never suggests a word that is there)
 */
export default function WordsEditor({ label, words = [], onChange, addLabel, placeholder, hint, outline = false }) {
  const example = Array.isArray(placeholder) ? placeholder.find((p) => !words.some((w) => w.toLowerCase() === p.toLowerCase())) : placeholder
  const [text, setText] = useState('')
  const [error, setError] = useState('')
  const fieldRef = useRef(null)
  const removeRefs = useRef([])
  const listId = useId()

  const add = () => {
    const t = clampCategory(String(text).trim()).trim()
    if (!t) return
    const next = addCategory(words, t)
    if (!next) {
      setError(words.includes(t) ? `${t} is already there.` : 'That list is full.')
      return
    }
    onChange(next)
    setText('')
    setError('')
  }

  const remove = (i) => {
    onChange(words.filter((_, j) => j !== i))
    // The chip takes its focused button with it: go to the next one, else the field.
    requestAnimationFrame(() => {
      const next = removeRefs.current[i] || removeRefs.current[i - 1]
      if (next && document.contains(next)) next.focus()
      else fieldRef.current?.focus()
    })
  }

  return (
    <div className={s.group}>
      <FieldLabel id={listId}>
        {label}
      </FieldLabel>
      {words.length > 0 && (
        <ul className={s.chips} aria-labelledby={listId}>
          {words.map((w, i) => (
            <Chip
              as="li"
              key={w}
              outline={outline}
              onRemove={() => remove(i)}
              removeLabel={`Remove ${w}`}
              removeRef={(el) => {
                removeRefs.current[i] = el
              }}
            >
              {w}
            </Chip>
          ))}
        </ul>
      )}
      <Field
        ref={fieldRef}
        label={addLabel}
        value={text}
        placeholder={example}
        maxLength={80}
        error={error || undefined}
        hint={hint}
        autoComplete="off"
        onChange={(e) => {
          setText(e.target.value)
          if (error) setError('')
        }}
        onKeyDown={(e) => {
          // Enter adds the word here; it never submits the page's form.
          if (e.key === 'Enter') {
            e.preventDefault()
            add()
          }
        }}
        trailing={
          <Button variant="text" size="sm" icon={<Icons.plus size={16} />} onClick={add} aria-disabled={!text.trim() || undefined} className={s.inFieldButton}>
            Add
          </Button>
        }
      />
    </div>
  )
}
