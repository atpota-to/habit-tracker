// Quick picks (D8, DD4): the amounts a check-in card and the log sheet offer
// with one tap ("5 km", "10 km"). Chips with a remove button and "+ Add",
// which opens a field for the figure. At most 12 (the lexicon's limit).
import { useId, useRef, useState } from 'react'
import { Button, Chip, Field, FieldLabel, Icons } from '../../../ui'
import { emptyPreset } from '../../../utils/trackerDraft.js'
import { formatNum } from '../../../utils/format.js'
import s from './Form.module.css'

export const MAX_PICKS = 12

const figure = (v) => {
  const n = Number(String(v).replace(',', '.'))
  return Number.isFinite(n) ? n : null
}

/**
 * @param {{ form: object }} props  the shared tracker form (draft, patchConfig)
 */
export default function PicksEditor({ form }) {
  const { draft, patchConfig, surface } = form
  const rows = (draft.config?.presets || []).filter((p) => String(p.value).trim() !== '')
  const unit = (draft.config?.unit || '').trim()
  const scale = Number(draft.config?.scale) || 0
  const [adding, setAdding] = useState(false)
  const [text, setText] = useState('')
  const [error, setError] = useState('')
  const addRef = useRef(null)
  const fieldRef = useRef(null)
  const removeRefs = useRef([])
  const labelId = useId()
  const words = (p) => `${formatNum(figure(p.value) ?? 0)}${unit ? ` ${unit}` : ''}`

  const open = () => {
    setAdding(true)
    requestAnimationFrame(() => fieldRef.current?.focus())
  }
  const close = () => {
    setAdding(false)
    setText('')
    setError('')
    requestAnimationFrame(() => addRef.current?.focus())
  }
  const add = () => {
    const n = figure(text)
    if (n == null || String(text).trim() === '') {
      setError('Use a number, like 5.')
      return
    }
    const rounded = Math.round(n * 10 ** scale) / 10 ** scale
    if (rows.some((p) => figure(p.value) === rounded)) {
      setError(`${formatNum(rounded)} is already a quick pick.`)
      return
    }
    const next = [...rows, { ...emptyPreset(), value: String(rounded) }].sort((a, b) => figure(a.value) - figure(b.value))
    patchConfig({ presets: next })
    setText('')
    setError('')
    if (next.length >= MAX_PICKS) close()
  }
  const remove = (i) => {
    patchConfig({ presets: rows.filter((_, j) => j !== i) })
    requestAnimationFrame(() => {
      const next = removeRefs.current[i] || removeRefs.current[i - 1]
      if (next && document.contains(next)) next.focus()
      else addRef.current?.focus()
    })
  }

  return (
    <div className={s.group}>
      <FieldLabel id={labelId}>
        Quick picks
      </FieldLabel>
      <ul className={s.chips} aria-labelledby={labelId}>
        {rows.map((p, i) => (
          <Chip
            as="li"
            key={p.id || i}
            outline={surface === 'canvas'}
            onRemove={() => remove(i)}
            removeLabel={`Remove ${words(p)}`}
            removeRef={(el) => {
              removeRefs.current[i] = el
            }}
          >
            {words(p)}
          </Chip>
        ))}
        {!adding && rows.length < MAX_PICKS && (
          <li>
            <Button ref={addRef} variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={open} aria-label="Add a quick pick">
              Add
            </Button>
          </li>
        )}
      </ul>
      {adding && (
        <Field
          ref={fieldRef}
          label="New quick pick"
          type="number"
          unit={unit || undefined}
          value={text}
          error={error || undefined}
          onChange={(e) => {
            setText(e.target.value)
            if (error) setError('')
          }}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault()
              add()
            } else if (e.key === 'Escape') {
              e.preventDefault()
              e.stopPropagation()
              close()
            }
          }}
          trailing={
            <>
              <Button variant="text" size="sm" onClick={close} className={s.inFieldButton}>
                Done
              </Button>
              <Button variant="text" size="sm" icon={<Icons.plus size={16} />} onClick={add} className={s.inFieldButton}>
                Add
              </Button>
            </>
          }
        />
      )}
    </div>
  )
}
