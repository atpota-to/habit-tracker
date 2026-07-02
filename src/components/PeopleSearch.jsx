import { useState, useEffect, useRef } from 'react'
import { searchActorsTypeahead } from '../services/bskyService.js'
import { Avatar } from './FeedActivityCard.jsx'
import FollowButton from './FollowButton.jsx'
import { openUserProfile } from '../state/uiStore.js'

// Find people by Bluesky handle/name and follow them, to seed the following
// feed. Uses the same public typeahead as the challenge-invite flow.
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
    <div className="people-search">
      <input
        className="input"
        placeholder="Find people by handle…"
        value={q}
        onChange={(e) => setQ(e.target.value)}
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
      />
      {results.length > 0 && (
        <div className="people-list">
          {results.map((a) => (
            <div
              key={a.did}
              className="people-row"
              onClick={() => openUserProfile(a.did, a)}
              onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openUserProfile(a.did, a))}
              role="button"
              tabIndex={0}
            >
              <Avatar src={a.avatar} name={a.displayName || a.handle} size={32} />
              <div className="grow" style={{ minWidth: 0 }}>
                <div className="people-name">{a.displayName || a.handle}</div>
                <div className="people-handle">@{a.handle}</div>
              </div>
              <FollowButton did={a.did} />
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
