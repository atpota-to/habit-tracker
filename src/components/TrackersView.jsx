import { useState } from 'react'
import { AnimatePresence } from 'motion/react'
import { Plus, LayoutGrid } from 'lucide-react'
import { useTrackers, refresh } from '../state/trackerStore.js'
import { openCreate } from '../state/uiStore.js'
import { KIND_ORDER, KIND_META } from '../constants/kinds.js'
import TrackerCard from './TrackerCard.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'

const FILTERS = ['all', ...KIND_ORDER]

export default function TrackersView() {
  const { status, trackers, entriesByTracker } = useTrackers()
  const [filter, setFilter] = useState('all')

  const active = trackers.filter((t) => !t.value?.archivedAt)
  const visible = active.filter((t) => filter === 'all' || t.kind === filter)

  if (status === 'loading' && trackers.length === 0) {
    return (
      <div>
        <div className="page-title">
          <h1>Trackers</h1>
        </div>
        <TrackersSkeleton />
      </div>
    )
  }

  if (status === 'error' && trackers.length === 0) {
    return (
      <div className="stack">
        <div className="page-title">
          <h1>Trackers</h1>
        </div>
        <div className="banner-error">
          Couldn’t load your trackers.{' '}
          <button className="linklike" style={{ color: 'inherit', textDecoration: 'underline' }} onClick={refresh}>
            Retry
          </button>
        </div>
      </div>
    )
  }

  return (
    <div>
      <div className="page-title">
        <h1>Trackers</h1>
        <span className="count tnum">{active.length}</span>
      </div>

      {active.length > 0 && (
        <div className="row wrap" style={{ gap: 8, marginBottom: 16 }}>
          {FILTERS.map((f) => (
            <button
              key={f}
              className={`chip${filter === f ? ' chip-active' : ''}`}
              onClick={() => setFilter(f)}
              style={f !== 'all' ? { '--k': KIND_META[f].color } : undefined}
            >
              {f === 'all' ? 'All' : KIND_META[f].label}
            </button>
          ))}
        </div>
      )}

      {active.length === 0 ? (
        <div className="empty fade-in">
          <div className="empty-icon">
            <LayoutGrid size={24} />
          </div>
          <h3 style={{ color: 'var(--color-text)' }}>No trackers yet</h3>
          <p className="muted" style={{ marginTop: 6, marginBottom: 16 }}>
            Create your first tracker to start logging.
          </p>
          <button className="btn btn-primary" onClick={openCreate}>
            <Plus size={16} /> New tracker
          </button>
        </div>
      ) : visible.length === 0 ? (
        <div className="empty">
          <p className="muted">No {KIND_META[filter]?.label.toLowerCase()} trackers.</p>
        </div>
      ) : (
        <div className="tracker-grid">
          <AnimatePresence mode="popLayout" initial={false}>
            {visible.map((t) => (
              <TrackerCard key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
            ))}
          </AnimatePresence>
        </div>
      )}
    </div>
  )
}
