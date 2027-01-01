// Find people (D11's search button, DD5's header field): Bluesky accounts by
// name or handle (hooks/useActorSearch over the public Bluesky AppView,
// debounced, stale answers dropped), each opening their profile.
//
// The ARIA 1.2 combobox with a list popup: the field is role="combobox"
// (aria-expanded, aria-controls, aria-activedescendant), the results a
// role="listbox" of role="option" rows that never take focus. Down and Up
// move through them (wrapping), Enter opens the one marked (else the first),
// Esc closes the list, then clears, then leaves (`onLeave`, the phone's
// search row folding away). A polite status says how many were found, or that
// nobody matched, once the answer for what was typed is in.
//
// `float`: the list drops over the page under the field (the desktop
// header); otherwise it sits in the flow under it (the phone).
import { forwardRef, useEffect, useId, useState } from 'react'
import { Avatar, SearchField } from '../../ui'
import { openProfile } from '../../app/nav.js'
import { useActorSearch } from '../../hooks/useActorSearch.js'
import { useOnline } from '../../state/syncStore.js'
import s from './Friends.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const MIN = 2

const PeopleSearch = forwardRef(function PeopleSearch({ float = false, size = 'md', onLeave, tapFocus = false, className, kbd }, ref) {
  const uid = useId()
  const listId = `${uid}-list`
  const optId = (i) => `${uid}-o${i}`
  const [q, setQ] = useState('')
  const [open, setOpen] = useState(false)
  const [active, setActive] = useState(-1)
  const online = useOnline()
  const { results, loading, settled, failed } = useActorSearch(q, { limit: 8, minLength: MIN })
  const typed = q.trim().replace(/^@/, '')
  const expanded = open && typed.length >= MIN
  useEffect(() => setActive(-1), [q])

  const choose = (r) => {
    if (!r?.did) return
    setOpen(false)
    openProfile(r.did, { hint: { handle: r.handle, displayName: r.displayName, avatar: r.avatar } })
  }

  const onKeyDown = (e) => {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      if (!results.length) return
      e.preventDefault()
      setOpen(true)
      const step = e.key === 'ArrowDown' ? 1 : -1
      setActive((i) => (i < 0 ? (step > 0 ? 0 : results.length - 1) : (i + step + results.length) % results.length))
    } else if (e.key === 'Enter') {
      if (!expanded || !results.length) return
      e.preventDefault()
      choose(results[active >= 0 ? active : 0])
    } else if (e.key === 'Escape') {
      e.preventDefault()
      e.stopPropagation()
      if (expanded) setOpen(false)
      else if (q) setQ('')
      else onLeave?.()
    }
  }

  let status = ''
  if (expanded) {
    if (online === false) status = 'Searching needs a connection.'
    else if (loading && !results.length) status = 'Searching…'
    else if (failed) status = 'Couldn’t search just now.'
    else if (settled && !results.length) status = `No one on Bluesky matches “${typed}”.`
    else if (settled) status = `${results.length} ${results.length === 1 ? 'person' : 'people'} found`
  }
  const showStatus = expanded && status && !(settled && results.length)

  return (
    <div className={cx(s.search, float && s.searchFloat, className)}>
      <SearchField
        ref={ref}
        size={size}
        label="Find people"
        placeholder="Find people by name or handle"
        kbd={kbd}
        data-shortcut="search"
        // Opened by a tap on Find people: that tap is the deliberate act, so
        // the phone's autofocus guard leaves the field focused.
        data-tap-focus={tapFocus ? '' : undefined}
        role="combobox"
        aria-autocomplete="list"
        aria-expanded={expanded}
        aria-controls={listId}
        aria-activedescendant={expanded && active >= 0 ? optId(active) : undefined}
        value={q}
        onChange={(e) => {
          setQ(e.target.value)
          setOpen(true)
        }}
        onFocus={() => setOpen(true)}
        onBlur={() => setOpen(false)}
        onClear={() => setQ('')}
        onKeyDown={onKeyDown}
      />
      <div className={cx(s.popup, float && s.popupFloat)} hidden={!expanded || (!results.length && !showStatus)}>
        <ul id={listId} role="listbox" aria-label="People on Bluesky" className={s.options}>
          {expanded &&
            results.map((r, i) => (
              <li
                key={r.did}
                id={optId(i)}
                role="option"
                aria-selected={i === active}
                className={s.option}
                data-active={i === active || undefined}
                // Keep focus in the field; the click opens the profile.
                onMouseDown={(e) => e.preventDefault()}
                onClick={() => choose(r)}
              >
                <Avatar name={r.displayName || r.handle} src={r.avatar || undefined} size={36} />
                <span className={s.optionWords}>
                  <span className={s.optionName}>{r.displayName || `@${r.handle}`}</span>
                  {r.displayName && <span className={s.optionHandle}>@{r.handle}</span>}
                </span>
              </li>
            ))}
        </ul>
        {showStatus && (
          <p className={s.searchNote} aria-hidden="true">
            {status}
          </p>
        )}
      </div>
      <span role="status" className="sr">
        {status}
      </span>
    </div>
  )
})

export default PeopleSearch
