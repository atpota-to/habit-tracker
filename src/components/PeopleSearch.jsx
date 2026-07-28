import { useState, useEffect, useRef } from 'react'
import { Search } from 'lucide-react'
import Row, { List } from './grain/Row.jsx'
import { Ident } from './grain/Avatar.jsx'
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
  const timer = useRef(null)

  useEffect(() => {
    if (timer.current) clearTimeout(timer.current)
    const query = q.trim()
    if (!query) {
      setResults([])
      return
    }
    timer.current = setTimeout(async () => {
      setResults(await searchActorsTypeahead(query, 8))
    }, 220)
    return () => timer.current && clearTimeout(timer.current)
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

      {results.length > 0 && (
        <List>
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
    </div>
  )
}
