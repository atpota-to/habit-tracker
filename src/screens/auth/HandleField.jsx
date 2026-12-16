// The sign-in's handle field with Bluesky handle suggestions (data-map §6.14:
// hooks/useActorSearch over the public AppView's typeahead, 2+ characters,
// 220 ms). An accessible combobox (the ARIA 1.2 list autocomplete pattern):
// the text input is role="combobox" with aria-expanded and aria-controls; the
// suggestions are a listbox under it; ↓ and ↑ move through them (focus stays
// in the field, aria-activedescendant follows), Enter or a press picks one,
// Esc closes the list (a second Esc is the field's own), Tab leaves. Picking
// fills the handle and keeps focus in the field, so Enter then looks it up.
// How many suggestions there are is said once, politely, after they land.
import { forwardRef, useEffect, useId, useRef, useState } from 'react'
import { Avatar, Field } from '../../ui'
import { useActorSearch } from '../../hooks/useActorSearch.js'
import s from './HandleField.module.css'

const HandleField = forwardRef(function HandleField({ value, onChange, error, hint, disabled }, ref) {
  const listId = useId()
  const optId = (i) => `${listId}-o${i}`
  const [open, setOpen] = useState(false)
  const [active, setActive] = useState(-1)
  // The words just picked: no list for them until the next keystroke.
  const picked = useRef(null)
  const query = picked.current === value ? '' : value
  const { results, settled } = useActorSearch(query, { limit: 6, minLength: 2 })
  const shown = open && results.length > 0
  const [said, setSaid] = useState('')

  useEffect(() => setActive(-1), [results])
  useEffect(() => {
    if (!open || !settled) return undefined
    const t = setTimeout(() => setSaid(results.length ? `${results.length} ${results.length === 1 ? 'suggestion' : 'suggestions'}. Use the arrow keys to pick one.` : ''), 400)
    return () => clearTimeout(t)
  }, [open, settled, results])

  const pick = (a) => {
    if (!a?.handle) return
    picked.current = a.handle
    onChange(a.handle)
    setOpen(false)
    setActive(-1)
    setSaid(`${a.handle} picked`)
  }

  const onKeyDown = (e) => {
    if (e.nativeEvent?.isComposing) return
    if (e.key === 'ArrowDown') {
      if (!results.length) return
      e.preventDefault()
      setOpen(true)
      setActive((i) => (i + 1) % results.length)
    } else if (e.key === 'ArrowUp') {
      if (!results.length) return
      e.preventDefault()
      setOpen(true)
      setActive((i) => (i <= 0 ? results.length - 1 : i - 1))
    } else if (e.key === 'Enter') {
      if (shown && active >= 0) {
        e.preventDefault()
        pick(results[active])
      }
    } else if (e.key === 'Escape') {
      if (shown) {
        e.preventDefault()
        e.stopPropagation()
        setOpen(false)
        setActive(-1)
      }
    } else if (e.key === 'Tab') {
      setOpen(false)
    }
  }

  return (
    <div className={s.wrap}>
      <Field
        ref={ref}
        label="Your handle"
        placeholder="you.bsky.social"
        hint={hint}
        error={error}
        value={value}
        disabled={disabled}
        onChange={(e) => {
          picked.current = null
          onChange(e.target.value)
          setOpen(true)
        }}
        onFocus={() => setOpen(true)}
        onBlur={() => setOpen(false)}
        onKeyDown={onKeyDown}
        role="combobox"
        aria-autocomplete="list"
        aria-expanded={shown ? 'true' : 'false'}
        aria-controls={listId}
        aria-activedescendant={shown && active >= 0 ? optId(active) : undefined}
        autoCapitalize="none"
        autoCorrect="off"
        autoComplete="username"
        spellCheck={false}
        enterKeyHint="go"
      />
      <ul id={listId} role="listbox" aria-label="Suggested handles" className={s.list} hidden={!shown}>
        {shown &&
          results.map((a, i) => (
            <li
              key={a.did}
              id={optId(i)}
              role="option"
              aria-selected={i === active ? 'true' : 'false'}
              className={s.option}
              data-active={i === active ? '' : undefined}
              // A press keeps focus in the field (it would blur and close the list).
              onMouseDown={(e) => e.preventDefault()}
              onClick={() => pick(a)}
            >
              <Avatar name={a.displayName || a.handle} src={a.avatar || undefined} size={36} />
              <span className={s.words}>
                <span className={s.name}>{a.displayName || a.handle}</span>
                {a.displayName && <span className={s.handle}>@{a.handle}</span>}
              </span>
            </li>
          ))}
      </ul>
      <span className="sr" role="status" aria-live="polite">
        {said}
      </span>
    </div>
  )
})

export default HandleField
