// PeoplePicker: find people on Bluesky by name or handle and gather them
// (hooks/useActorSearch, the public AppView's typeahead), for inviting
// people to a challenge or adding members to a group (P5.4, P6.10).
//
//   <PeoplePicker value={people} onChange={setPeople} label="Invite people" />
//   value: [{ did, handle, displayName }]
//
// The chosen are chips you can remove (focus moves to the next chip, else the
// search field); the matches are rows you tap to add, named with `verb`
// ("Invite Rowan, @rowan…", "Add Rowan, @rowan…"). Searching needs a
// connection, and says so offline; a search that didn't answer says so (not
// that nobody matches), with Try again for the same words (once it answers
// and the button goes, focus goes back to the search field: the picker may
// sit in a sheet, where the page behind is inert); the status line
// stays in the page while empty, so what it says next is announced. Accounts you blocked, or who
// blocked you, are left out. `inputRef` reaches the search field (a sheet's
// initialFocus). Enter in the search adds the top match and never submits
// the form the picker sits in (making a group or a challenge is the page's
// own button, never a side effect of finding someone).
import { useId, useLayoutEffect, useRef, useState } from 'react'
import { Avatar, Button, Chip, FieldLabel, Icons, List, ListRow, SearchField } from '../../ui'
import { useActorSearch } from '../../hooks/useActorSearch.js'
import { useChallengeBlocks } from '../../hooks/useChallengeBlocks.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSync } from '../../state/syncStore.js'
import s from './NewChallenge.module.css'

export default function PeoplePicker({ value = [], onChange, label = 'Invite people', verb = 'Invite', hint, max = 50, exclude = [], inputRef }) {
  const id = useId()
  const [query, setQuery] = useState('')
  const { online } = useSync()
  const { session } = useAuth()
  const blocked = useChallengeBlocks(session?.did || null)
  const searchRef = useRef(null)
  const setSearch = (el) => {
    searchRef.current = el
    if (typeof inputRef === 'function') inputRef(el)
    else if (inputRef) inputRef.current = el
  }
  const removeRefs = useRef([])
  const skip = [...value.map((p) => p.did), ...exclude, ...blocked, ...(session?.did ? [session.did] : [])]
  const { results, loading, settled, failed, retry } = useActorSearch(online ? query : '', { exclude: skip, limit: 6 })
  const full = value.length >= max
  const searchFailed = online && !!query.trim() && failed
  // Try again went with the failure it answered: focus, left on nothing, goes back to the search.
  const retried = useRef(false)
  const retryNow = () => {
    retried.current = true
    retry()
  }
  useLayoutEffect(() => {
    if (searchFailed || !retried.current) return
    retried.current = false
    const at = typeof document !== 'undefined' ? document.activeElement : null
    if (!at || at === document.body) searchRef.current?.focus()
  }, [searchFailed])

  const add = (p) => {
    if (full || value.some((x) => x.did === p.did)) return
    onChange?.([...value, { did: p.did, handle: p.handle, displayName: p.displayName || '' }])
    setQuery('')
    searchRef.current?.focus()
  }
  const remove = (i) => {
    const next = value.filter((_, j) => j !== i)
    onChange?.(next)
    requestAnimationFrame(() => {
      const to = removeRefs.current[i] || removeRefs.current[i - 1]
      if (next.length && to) to.focus()
      else searchRef.current?.focus()
    })
  }

  const status = !online
    ? 'Finding people needs a connection.'
    : query.trim() && failed
      ? 'Couldn’t search just now.'
      : query.trim() && settled && !results.length
        ? 'Nobody matches that yet.'
        : ''

  return (
    <div className={s.picker}>
      <FieldLabel id={`${id}-l`} htmlFor={`${id}-q`}>
        {label}
      </FieldLabel>
      {hint && (
        <p id={`${id}-h`} className={s.hint}>
          {hint}
        </p>
      )}
      {value.length > 0 && (
        <ul className={s.chips} aria-label="Invited">
          {value.map((p, i) => (
            <Chip
              key={p.did}
              as="li"
              tone="neutral"
              size="lg"
              onRemove={() => remove(i)}
              removeLabel={`Remove ${p.displayName || `@${p.handle}`}`}
              removeRef={(el) => {
                removeRefs.current[i] = el
              }}
            >
              {p.displayName || `@${p.handle}`}
            </Chip>
          ))}
        </ul>
      )}
      <SearchField
        ref={setSearch}
        id={`${id}-q`}
        label={label}
        placeholder="Find people by name or handle"
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        onClear={() => setQuery('')}
        onKeyDown={(e) => {
          if (e.key !== 'Enter' || e.nativeEvent?.isComposing) return
          e.preventDefault()
          if (online && query.trim() && results.length) add(results[0])
        }}
        disabled={full}
        aria-describedby={[hint ? `${id}-h` : '', status ? `${id}-s` : ''].filter(Boolean).join(' ') || undefined}
        autoComplete="off"
      />
      <p id={`${id}-s`} className={[s.hint, s.status, searchFailed ? s.statusFailed : ''].filter(Boolean).join(' ')} role="status">
        {searchFailed ? (
          <>
            <Icons.alert size={16} />
            <span>{status}</span>
          </>
        ) : (
          status || (loading && query.trim() ? <span className="sr">Searching</span> : null)
        )}
      </p>
      {searchFailed && (
        <div className={s.retry}>
          <Button variant="text" size="sm" onClick={retryNow} busy={loading} busyLabel="Searching again">
            Try again
          </Button>
        </div>
      )}
      {online && query.trim() && results.length > 0 && (
        <List label="Matches" className={s.matches}>
          {results.map((p) => (
            <ListRow
              key={p.did}
              size="md"
              title={p.displayName || `@${p.handle}`}
              subtitle={p.displayName ? `@${p.handle}` : undefined}
              leading={<Avatar name={p.displayName || p.handle} size={36} />}
              onClick={() => add(p)}
              chevron={false}
              aria-label={`${verb} ${p.displayName || p.handle}, @${p.handle}`}
            />
          ))}
        </List>
      )}
    </div>
  )
}
