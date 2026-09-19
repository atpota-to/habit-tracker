import { useState } from 'react'
import { Search, X } from 'lucide-react'
import Row, { Group } from './grain/Row.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useTrackers } from '../state/trackerStore.js'
import { substrateOf, hasActiveGoal, SUBSTRATE_META } from '../constants/kinds.js'
import { sameRepo } from '../utils/spaceUri.js'

// Searchable list of the current user's linkable trackers — only ones that carry
// an active goal (that goal IS the completion signal for a linked milestone) and
// are not archived. Re-validates every render off the live store, so a
// since-orphaned or goal-removed tracker disappears from the picker. `onPick(t)`
// receives the chosen tracker; `excludeUris` hides trackers already linked (and the
// project itself).
//
// Grain: a search row over a hairline-bounded run of rows. Substrates are told
// apart by NAME, never by colour.
//
// `owner` is the record that will STORE the chosen URI (the project). Only
// trackers in the same repo are offered: a milestone in a public project can't
// link a tracker in a private space without publishing that space's URI.
export default function LinkedTrackerPicker({ onPick, excludeUris = [], owner = null }) {
  const state = useTrackers()
  const [q, setQ] = useState('')
  const query = q.trim().toLowerCase()

  const options = (state.trackers || []).filter(
    (t) =>
      hasActiveGoal(t) &&
      !t.value?.archivedAt &&
      !excludeUris.includes(t.uri) &&
      sameRepo(t, owner) &&
      (!query || (t.value?.name || '').toLowerCase().includes(query)),
  )

  return (
    <div>
      <div className="g-search">
        <Search size={16} aria-hidden="true" />
        <input
          className="g-search-in"
          type="search"
          placeholder="Search your goal trackers…"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          aria-label="Search your goal trackers"
        />
        {q && (
          <button
            type="button"
            className="g-btn g-btn--quiet g-btn--icon"
            onClick={() => setQ('')}
            aria-label="Clear search"
          >
            <X size={16} />
          </button>
        )}
      </div>
      {/* `bare` — this always sits under a "Link" head that already names it. */}
      {options.length === 0 ? (
        <EmptyState bare>Nothing to link yet. Give a tracker a goal first, then it can stand in for a milestone.</EmptyState>
      ) : (
        <Group>
          {options.map((t) => (
            <Row
              key={t.uri}
              label={t.value?.name || 'Untitled'}
              sub={SUBSTRATE_META[substrateOf(t)]?.label}
              value="Link"
              tone="quiet"
              onPress={() => onPick(t)}
              chevron
            />
          ))}
        </Group>
      )}
    </div>
  )
}
