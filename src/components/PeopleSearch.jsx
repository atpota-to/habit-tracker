import { useState, useEffect } from 'react'
import { Search } from 'lucide-react'
import Row, { List } from './grain/Row.jsx'
import { Ident } from './grain/Avatar.jsx'
import EmptyState from './grain/EmptyState.jsx'
import FollowButton from './FollowButton.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'
import { openUserProfile } from '../state/uiStore.js'

// Find people by Bluesky handle/name and follow them, to seed the following
// feed. Uses the same public typeahead as the challenge-invite flow
// (app.bsky.actor.searchActorsTypeahead).
//
// GRAIN: a 2u search row over a hairline list of 2u rows. The identity cluster
// is the control that opens the profile; Follow sits at the right of the row,
// so the row holds two real controls (.g-row--pe).
export default function PeopleSearch() {
  const [q, setQ] = useState('')
  const [results, setResults] = useState([])
  // `settled` separates "matched nobody" from "still debouncing / in flight" —
  // a submitted query that finds no one must say so, not render nothing.
  const [settled, setSettled] = useState(false)

  useEffect(() => {
    const query = q.trim()
    setSettled(false)
    if (!query) {
      setResults([])
      return
    }
    let alive = true
    const t = setTimeout(async () => {
      const found = await searchActorsTypeahead(query, 8)
      // A late response for a superseded query must not settle the current one.
      if (!alive) return
      setResults(found)
      setSettled(true)
    }, 220)
    return () => {
      alive = false
      clearTimeout(t)
    }
  }, [q])

  return (
    <div>
      <div className="g-search">
        <Search size={16} aria-hidden="true" />
        <input
          className="g-search-in"
          type="search"
          placeholder="Find people by handle…"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          aria-label="Find people by handle"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
      </div>

      {/* The search row's own hairline opens the run — the list's border-top
          would stack a doubled 2px rule under the field. */}
      {results.length > 0 && (
        <List data-top="false">
          {results.map((a) => (
            <Row key={a.did} units={2} rowClassName="g-row--pe">
              <Ident
                className="g-grow"
                src={a.avatar}
                name={a.displayName || a.handle}
                handle={`@${a.handle}`}
                size={28}
                onPress={() => openUserProfile(a.did, a)}
                aria-label={`View @${a.handle}'s profile`}
              />
              <FollowButton did={a.did} />
            </Row>
          ))}
        </List>
      )}

      {settled && q.trim() && results.length === 0 && (
        <EmptyState bare>Nothing matches “{q.trim()}”.</EmptyState>
      )}
    </div>
  )
}
