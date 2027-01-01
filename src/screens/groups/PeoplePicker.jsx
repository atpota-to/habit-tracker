// PeoplePicker: find people on Bluesky by name or handle and gather them
// (hooks/useActorSearch, the public AppView's typeahead), for inviting
// people to a challenge or adding members to a group (P5.4, P6.10).
//
//   <PeoplePicker value={people} onChange={setPeople} label="Invite people" />
//   value: [{ did, handle, displayName }]
//
// The chosen are chips you can remove (focus moves to the next chip, else the
// search field); the matches are rows you tap to add, each read with `verb`
// first ("Invite Rowan @rowan…", "Add Rowan @rowan…"). Searching needs a
// connection, and says so offline; a search that didn't answer says so (not
// that nobody matches), with Try again for the same words (once it answers
// and the button goes, focus goes back to the search field: the picker may
// sit in a sheet, where the page behind is inert); the status line
// stays in the page while empty, so what it says next is announced. A
// hidden status beside it says what the screen shows without words (WCAG
// 4.1.3): "6 people found" once the matches land, "Mira Okafor added, 1
// invited" (or "2 to add") and "Mira Okafor removed". Accounts you blocked,
// or who blocked you, are left out. `inputRef` reaches the search field (a
// sheet's initialFocus). Enter in the search adds the top match and never submits
// the form the picker sits in (making a group or a challenge is the page's
// own button, never a side effect of finding someone). Down moves from the
// search into the matches, Up and Down move between them, and Up from the
// first goes back to the search.
import { useId, useLayoutEffect, useRef, useState } from 'react'
import { Avatar, Button, Chip, FieldLabel, Icons, List, ListRow, SearchField } from '../../ui'
import { useActorSearch } from '../../hooks/useActorSearch.js'
import { useChallengeBlocks } from '../../hooks/useChallengeBlocks.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useOnline } from '../../state/syncStore.js'
import s from './NewChallenge.module.css'

export default function PeoplePicker({ value = [], onChange, label = 'Invite people', verb = 'Invite', hint, max = 50, exclude = [], inputRef }) {
  const id = useId()
  const [query, setQuery] = useState('')
  const online = useOnline()
  const { session } = useAuth()
  const { blocked } = useChallengeBlocks(session?.did || null)
  const searchRef = useRef(null)
  const setSearch = (el) => {
    searchRef.current = el
    if (typeof inputRef === 'function') inputRef(el)
    else if (inputRef) inputRef.current = el
  }
  const removeRefs = useRef([])
  const matchRefs = useRef([])
  // What the last add or remove did, for the hidden status; `n` makes the same words a new message.
  const [said, setSaid] = useState({ text: '', n: 0 })
  const say = (text) => setSaid((x) => ({ text, n: x.n + 1 }))
  const nameOf = (p) => p.displayName || `@${p.handle}`
  const countWords = (n) => (verb === 'Invite' ? `${n} invited` : `${n} to add`)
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
    say(`${nameOf(p)} added, ${countWords(value.length + 1)}`)
    searchRef.current?.focus()
  }
  const remove = (i) => {
    const next = value.filter((_, j) => j !== i)
    onChange?.(next)
    if (value[i]) say(`${nameOf(value[i])} removed`)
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
  // The hidden status: searching, how many it found, or what the last add or remove did.
  const shown = online && query.trim() ? results.length : 0
  const heard = status
    ? ''
    : query.trim() && loading
      ? 'Searching'
      : query.trim() && settled && shown
        ? `${shown} ${shown === 1 ? 'person' : 'people'} found`
        : query.trim()
          ? ''
          : said.text
  const toMatch = (i) => matchRefs.current[i]?.focus()
  const onMatchKey = (e, i) => {
    if (e.key === 'ArrowDown') {
      e.preventDefault()
      if (i < shown - 1) toMatch(i + 1)
    } else if (e.key === 'ArrowUp') {
      e.preventDefault()
      if (i > 0) toMatch(i - 1)
      else searchRef.current?.focus()
    }
  }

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
        <ul className={s.chips} aria-label={verb === 'Invite' ? 'Invited' : 'To add'}>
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
        onChange={(e) => {
          setQuery(e.target.value)
          // Said once: a new search doesn't say it again when it clears.
          if (said.text) setSaid((x) => ({ ...x, text: '' }))
        }}
        onClear={() => setQuery('')}
        onKeyDown={(e) => {
          if (e.key === 'ArrowDown' && shown) {
            e.preventDefault()
            toMatch(0)
            return
          }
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
          status
        )}
      </p>
      {/* Out of the column's flow (.sr is absolute), so it never moves the rows. */}
      <span role="status" className="sr">
        {heard && <span key={heard === said.text ? `said-${said.n}` : heard}>{heard}</span>}
      </span>
      {searchFailed && (
        <div className={s.retry}>
          <Button variant="text" size="sm" onClick={retryNow} busy={loading} busyLabel="Searching again">
            Try again
          </Button>
        </div>
      )}
      {online && query.trim() && results.length > 0 && (
        <List label="Matches" className={s.matches}>
          {results.map((p, i) => (
            // Named by its words, the verb first in hidden text ("Invite Mira
            // Okafor @mira…"), so the name holds what the row shows (WCAG 2.5.3).
            <ListRow
              key={p.did}
              ref={(el) => {
                matchRefs.current[i] = el
              }}
              size="md"
              title={
                <>
                  <span className="sr">{verb} </span>
                  {nameOf(p)}
                </>
              }
              subtitle={p.displayName ? `@${p.handle}` : undefined}
              leading={<Avatar name={p.displayName || p.handle} size={36} />}
              onClick={() => add(p)}
              onKeyDown={(e) => onMatchKey(e, i)}
              chevron={false}
            />
          ))}
        </List>
      )}
    </div>
  )
}
