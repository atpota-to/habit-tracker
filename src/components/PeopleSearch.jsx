import { useState, useEffect } from 'react'
import Row, { Group } from './mt/Row.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import Avatar from './mt/Avatar.jsx'
import Empty from './mt/Empty.jsx'
import FollowButton from './FollowButton.jsx'
import { searchActorsTypeahead } from '../services/bskyService.js'
import { openUserProfile } from '../state/uiStore.js'

// Find people by handle and follow them, to seed the Following timeline. The
// same public typeahead the league-invite flow uses
// (app.bsky.actor.searchActorsTypeahead).
//
// MULTITRACK: one 16px input with an ink line under it, then a run of rows —
// avatar, name, handle, the follow word. The row holds two real controls, so
// the identity is its own button rather than the row being one.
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
      <Field k="Find people">
        <TextInput
          type="search"
          placeholder="you.bsky.social"
          value={q}
          onChange={setQ}
          label="Find people by handle"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
          enterKeyHint="search"
        />
      </Field>

      {results.length > 0 ? (
        <Group className="mt-mt-2">
          {results.map((a) => (
            <Row key={a.did} style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}>
              <Avatar src={a.avatar} name={a.displayName || a.handle} size={26} />
              <button
                type="button"
                className="mt-ident"
                onClick={() => openUserProfile(a.did, a)}
                aria-label={`View @${a.handle}'s profile`}
              >
                <span className="mt-ellipsis">{a.displayName || a.handle}</span>
                <span className="mt-meta mt-dim mt-ellipsis">@{a.handle}</span>
              </button>
              <FollowButton did={a.did} />
            </Row>
          ))}
        </Group>
      ) : null}

      {settled && q.trim() && results.length === 0 ? <Empty copy={`Nothing matches “${q.trim()}”.`} /> : null}
    </div>
  )
}
