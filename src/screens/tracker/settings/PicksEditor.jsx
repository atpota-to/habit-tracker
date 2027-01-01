// Quick picks (D8, DD4): the amounts a check-in card and the log sheet offer
// with one tap ("5 km", "10 km"). Chips with a remove button and "+ Add",
// which opens a field for the figure. At most 12 (the lexicon's limit).
// A measured amount (D-24) types and reads them in its owner's unit, at that
// unit's places (the draft keeps them at full precision, so a change of unit
// re-expresses them exactly).
import { useId, useRef, useState } from 'react'
import { Button, Chip, Field, FieldLabel, Icons } from '../../../ui'
import { emptyPreset } from '../../../utils/trackerDraft.js'
import { typedNumber } from '../../../utils/scale.js'
import { formatNum, viewerLocale } from '../../../utils/format.js'
import { draftMeasure } from '../../../utils/trackerForm.js'
import { formatNumberIn } from '../../../utils/units.js'
import s from './Form.module.css'

export const MAX_PICKS = 12

// A pick the draft holds, as a number.
const figure = (v) => {
  const n = Number(v)
  return Number.isFinite(n) ? n : null
}

/**
 * @param {{ form: object }} props  the shared tracker form (draft, patchConfig)
 */
export default function PicksEditor({ form }) {
  const { draft, patchConfig, surface } = form
  const rows = (draft.config?.presets || []).filter((p) => String(p.value).trim() !== '')
  const dm = draftMeasure(draft)
  const unit = dm ? dm.unit : (draft.config?.unit || '').trim()
  // A measured pick is typed at the places it is read at; a free-text one at the precision.
  const scale = dm ? dm.places : Number(draft.config?.scale) || 0
  const round = (n) => Math.round(n * 10 ** scale) / 10 ** scale
  // "5 km", "3.11 mi": a figure as its chip says it.
  const say = (n) => (dm ? `${formatNumberIn(n, dm.unit, { trim: true, places: dm.places })} ${dm.unit}` : `${formatNum(n)}${unit ? ` ${unit}` : ''}`)
  const [adding, setAdding] = useState(false)
  const [text, setText] = useState('')
  const [error, setError] = useState('')
  const addRef = useRef(null)
  const fieldRef = useRef(null)
  const removeRefs = useRef([])
  const labelId = useId()
  const words = (p) => say(figure(p.value) ?? 0)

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
    const n = typedNumber(text, { locale: viewerLocale(), places: scale })
    if (!Number.isFinite(n) || text.trim() === '') {
      setError('Use a number, like 5.')
      return
    }
    const rounded = round(n)
    // A measured pick is kept at full precision (3.106… mi is 5 km): compared at the places shown.
    if (rows.some((p) => (dm ? round(figure(p.value) ?? NaN) : figure(p.value)) === rounded)) {
      setError(`${dm ? say(rounded) : formatNum(rounded)} is already a quick pick.`)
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
