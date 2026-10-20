// Find people to follow (data-map §6.9: "You follow nobody: people search
// with Follow"), shown on Friends while your Following feed has nobody in
// it. Bluesky accounts by name or handle (hooks/useActorSearch), as a list
// of rows: the row opens their profile, Follow beside it follows them at
// once. A plain list, not a combobox popup, so Follow can be a control of
// its own. Someone you blocked reads Blocked (profile/FollowButton).
import { useId, useState } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, List, ListRow, SearchField } from '../../ui'
import { YOU_PATH, profilePath } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useActorSearch } from '../../hooks/useActorSearch.js'
import { useSync } from '../../state/syncStore.js'
import FollowButton from '../profile/FollowButton.jsx'
import ReadFailed from './ReadFailed.jsx'
import s from './Friends.module.css'

const MIN = 2

export default function FindPeople() {
  const headId = useId()
  const [q, setQ] = useState('')
  const { session } = useAuth()
  const { online } = useSync()
  const { results, loading, settled, failed, retry } = useActorSearch(q, { limit: 8, minLength: MIN })
  const typed = q.trim().replace(/^@/, '')
  const asked = typed.length >= MIN
  // A search that didn't answer says so as every failed read does (ReadFailed,
  // its own status), and stays while Try again asks.
  const searchFailed = asked && failed && online !== false

  let status = ''
  if (asked) {
    if (online === false) status = 'Searching needs a connection.'
    else if (loading && !results.length) status = 'Searching…'
    else if (failed) status = 'Couldn’t search just now.'
    else if (settled && !results.length) status = `No one on Bluesky matches “${typed}”.`
    else if (settled) status = `${results.length} ${results.length === 1 ? 'person' : 'people'} found`
  }

  return (
    <section aria-labelledby={headId} className={s.finder}>
      <h3 id={headId} className="sr">
        Find people to follow
      </h3>
      <div role="search" aria-label="Find people to follow">
        <SearchField label="Find people to follow" placeholder="Find people by name or handle" value={q} onChange={(e) => setQ(e.target.value)} onClear={() => setQ('')} />
      </div>
      {asked && results.length > 0 && (
        <List label="People on Bluesky">
          {results.map((r) => {
            const me = r.did === session?.did
            const named = r.displayName || (r.handle ? `@${r.handle}` : '')
            return (
              <ListRow
                key={r.did}
                title={named || 'An account'}
                subtitle={r.displayName && r.handle ? `@${r.handle}` : undefined}
                leading={<Avatar name={r.displayName || r.handle || ''} src={r.avatar || undefined} size={40} />}
                href={me ? YOU_PATH : profilePath(r.did)}
                linkAs={Link}
                chevron={false}
                trailing={me ? undefined : <FollowButton did={r.did} name={named || undefined} size="sm" variant="secondary" />}
              />
            )
          })}
        </List>
      )}
      {searchFailed ? (
        <ReadFailed onRetry={retry} busy={loading}>
          Couldn’t search just now.
        </ReadFailed>
      ) : (
        status &&
        !(settled && results.length) && (
          <p className={s.finderNote} aria-hidden="true">
            {status}
          </p>
        )
      )}
      <span role="status" className="sr">
        {searchFailed ? '' : status}
      </span>
    </section>
  )
}
