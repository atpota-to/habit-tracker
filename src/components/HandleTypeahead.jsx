import { useState, useEffect, useRef } from 'react'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Avatar from './mt/Avatar.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// The invitee picker — a Bluesky handle typeahead building an allowlist of
// { did, handle, displayName, avatar }. `selected` is the current list;
// `onChange(next)` replaces it. Debounced public AppView search
// (app.bsky.actor.searchActorsTypeahead); already-chosen actors are filtered
// out of the results.
//
// MULTITRACK: a plain input, results as rows with a 20px square avatar, and
// the people chosen as rows with a "Remove" word. There are no chips and no
// dropdown panel (§J).
export default function HandleTypeahead({ selected = [], onChange }) {
  const [query, setQuery] = useState('')
  const [results, setResults] = useState([])
  const [loading, setLoading] = useState(false)
  const timer = useRef(null)

  useEffect(() => {
    const q = query.trim()
    if (timer.current) clearTimeout(timer.current)
    if (!q) {
      setResults([])
      setLoading(false)
      return undefined
    }
    // A late answer to a query the user has already retyped (or left) must not
    // land: the flag is read after the await, not before it.
    let live = true
    setLoading(true)
    timer.current = setTimeout(async () => {
      const actors = await searchActorsTypeahead(q, 8)
      if (!live) return
      const chosen = new Set(selected.map((s) => s.did))
      setResults(actors.filter((a) => !chosen.has(a.did)))
      setLoading(false)
    }, 220)
    return () => {
      live = false
      if (timer.current) clearTimeout(timer.current)
    }
  }, [query, selected])

  const add = (actor) => {
    if (!selected.some((s) => s.did === actor.did)) onChange([...selected, actor])
    setQuery('')
    setResults([])
  }
  const remove = (did) => onChange(selected.filter((s) => s.did !== did))

  return (
    <div className="mt-league-invite">
      <Field k="Handle">
        <TextInput
          type="search"
          value={query}
          onChange={setQuery}
          placeholder="Search a Bluesky handle…"
          label="Search a Bluesky handle"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
      </Field>

      {query.trim() ? (
        <Group>
          {loading ? <Row k="Searching…" v="" /> : null}
          {!loading && results.length === 0 ? <Row k="No matches" v="" /> : null}
          {!loading &&
            results.map((a) => (
              <Row key={a.did} onClick={() => add(a)} ariaLabel={`Invite @${a.handle}`}>
                <span className="mt-row-k">
                  <Avatar src={a.avatar} name={a.displayName || a.handle} size={20} />
                </span>
                <span className="mt-row-v mt-ellipsis">
                  {a.displayName || a.handle}
                  <span className="mt-dim"> @{a.handle}</span>
                </span>
                <span className="mt-row-t">Invite</span>
              </Row>
            ))}
        </Group>
      ) : null}

      {selected.length > 0 ? (
        <Group>
          {selected.map((a) => (
            <Row key={a.did}>
              <span className="mt-row-k">
                <Avatar src={a.avatar} name={a.displayName || a.handle} size={20} />
              </span>
              <span className="mt-row-v mt-ellipsis">@{a.handle}</span>
              <span className="mt-row-t">
                <Btn variant="text" onClick={() => remove(a.did)} ariaLabel={`Remove @${a.handle}`}>
                  Remove
                </Btn>
              </span>
            </Row>
          ))}
        </Group>
      ) : null}
    </div>
  )
}
