import { useState } from 'react'
import { Search, Link2 } from 'lucide-react'
import SubstrateIcon from './SubstrateIcon.jsx'
import { useTrackers } from '../state/trackerStore.js'
import { substrateOf, hasActiveGoal, SUBSTRATE_META } from '../constants/kinds.js'

// Searchable list of the current user's linkable trackers — only ones that carry
// an active goal (that goal IS the completion signal for a linked milestone) and
// are not archived. Re-validates every render off the live store, so a
// since-orphaned or goal-removed tracker disappears from the picker. `onPick(t)`
// receives the chosen tracker; `excludeUris` hides trackers already linked (and the
// project itself).
export default function LinkedTrackerPicker({ onPick, excludeUris = [] }) {
  const state = useTrackers()
  const [q, setQ] = useState('')
  const query = q.trim().toLowerCase()

  const options = (state.trackers || []).filter(
    (t) => hasActiveGoal(t) && !t.value?.archivedAt && !excludeUris.includes(t.uri) && (!query || (t.value?.name || '').toLowerCase().includes(query))
  )

  return (
    <div className="linked-picker">
      <div className="emoji-search">
        <Search size={15} className="muted" />
        <input className="emoji-search-input" placeholder="Search your goal trackers…" value={q} onChange={(e) => setQ(e.target.value)} />
      </div>
      <div className="linked-list">
        {options.length === 0 ? (
          <p className="tiny muted" style={{ padding: '8px 4px', margin: 0 }}>
            No goal-carrying trackers to link. Add a goal to a tracker first, then link it here.
          </p>
        ) : (
          options.map((t) => {
            const sub = substrateOf(t)
            return (
              <button key={t.uri} type="button" className="linked-option" onClick={() => onPick(t)}>
                <span className="linked-option-icon" style={{ color: SUBSTRATE_META[sub]?.color }}>
                  <SubstrateIcon substrate={sub} size={16} />
                </span>
                <span className="grow" style={{ textAlign: 'left', minWidth: 0 }}>
                  <span className="linked-option-name">{t.value?.name || 'Untitled'}</span>
                  <span className="tiny muted"> · {SUBSTRATE_META[sub]?.label}</span>
                </span>
                <Link2 size={14} className="muted" />
              </button>
            )
          })
        )}
      </div>
    </div>
  )
}
