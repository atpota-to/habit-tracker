import { useState, useEffect, useRef } from 'react'
import { X, Search } from 'lucide-react'
import Row, { List } from './grain/Row.jsx'
import Avatar from './grain/Avatar.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'

// Bluesky handle typeahead → builds an allowlist of { did, handle, displayName, avatar }.
// `selected` is the current list; `onChange(next)` updates it. Debounced public
// AppView search (app.bsky.actor.searchActorsTypeahead); already-selected actors
// are filtered out of the results.
//
// GRAIN: a 2u search row, results as 2u rows in a hairline list, and the chosen
// people as chips you tap to remove. No dropdown card, no rounded pills.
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
      return
    }
    setLoading(true)
    timer.current = setTimeout(async () => {
      const actors = await searchActorsTypeahead(q, 8)
      const chosen = new Set(selected.map((s) => s.did))
      setResults(actors.filter((a) => !chosen.has(a.did)))
      setLoading(false)
    }, 220)
    return () => timer.current && clearTimeout(timer.current)
  }, [query, selected])

  const add = (actor) => {
    if (!selected.some((s) => s.did === actor.did)) onChange([...selected, actor])
    setQuery('')
    setResults([])
  }
  const remove = (did) => onChange(selected.filter((s) => s.did !== did))

  return (
    <div>
      <div className="g-search">
        <Search size={16} aria-hidden="true" />
        <input
          className="g-search-in"
          type="search"
          placeholder="Search a Bluesky handle…"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          aria-label="Search a Bluesky handle"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
      </div>

      {/* data-top: the search row's own bottom hairline opens the run — the
          list's border-top on top of it doubled the rule under the box. */}
      {query.trim() && (
        <List data-top="false">
          {loading && (
            <Row units={1}>
              <span className="g-k">Searching…</span>
            </Row>
          )}
          {!loading && results.length === 0 && (
            <Row units={1}>
              <span className="g-k">No matches</span>
            </Row>
          )}
          {!loading &&
            results.map((a) => (
              <Row key={a.did} units={2} onPress={() => add(a)} aria-label={`Invite @${a.handle}`}>
                <span className="g-row-icon">
                  <Avatar src={a.avatar} name={a.displayName || a.handle} size={24} />
                </span>
                <span className="g-k g-k--stack g-grow g-trunc">
                  <b>{a.displayName || a.handle}</b>
                  <span className="g-sub g-trunc">@{a.handle}</span>
                </span>
              </Row>
            ))}
        </List>
      )}

      {selected.length > 0 && (
        <ChipStrip>
          {selected.map((a) => (
            <Chip key={a.did} selected onClick={() => remove(a.did)} ariaLabel={`Remove ${a.handle}`} icon={<X size={13} />}>
              @{a.handle}
            </Chip>
          ))}
        </ChipStrip>
      )}
    </div>
  )
}
