import { useEffect, useState } from 'react'
import { Compass, Search } from 'lucide-react'
import DiscoverTrackerCard from './DiscoverTrackerCard.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import Crossfade from './Crossfade.jsx'
import { SUBSTRATE_ORDER, SUBSTRATE_META } from '../constants/kinds.js'
import { loadDiscoverTrackers, isDiscoveryConfigured } from '../services/discoveryService.js'

const FILTERS = ['all', ...SUBSTRATE_ORDER]

export default function DiscoverView({ sort = 'popular' }) {
  const [kind, setKind] = useState('all')
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState('loading')
  const [items, setItems] = useState([])
  const [configured, setConfigured] = useState(isDiscoveryConfigured())

  useEffect(() => {
    let cancelled = false
    setStatus('loading')
    const t = setTimeout(() => {
      loadDiscoverTrackers({ kind, sort, search })
        .then((res) => {
          if (cancelled) return
          setConfigured(res.configured)
          setItems(res.items)
          setStatus('ready')
        })
        .catch(() => {
          if (!cancelled) setStatus('error')
        })
    }, search ? 250 : 0) // debounce typing
    return () => {
      cancelled = true
      clearTimeout(t)
    }
  }, [kind, sort, search])

  if (!configured) {
    return (
      <div className="empty fade-in">
        <div className="empty-icon">
          <Compass size={24} />
        </div>
        <h3>Discovery is coming soon</h3>
        <p className="muted" style={{ marginTop: 6 }}>
          Once the community AppView is live, you’ll browse public trackers here and save any of them to your own list in one tap.
        </p>
      </div>
    )
  }

  return (
    <div className="stack" style={{ gap: 14 }}>
      <div className="search-field">
        <Search size={16} className="search-icon" />
        <input
          className="input"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search public trackers"
        />
      </div>

      <div className="row wrap" style={{ gap: 8 }}>
        {FILTERS.map((f) => (
          <button
            key={f}
            className={`chip${kind === f ? ' chip-active' : ''}`}
            onClick={() => setKind(f)}
            style={f !== 'all' ? { '--k': SUBSTRATE_META[f].color } : undefined}
          >
            {f === 'all' ? 'All' : SUBSTRATE_META[f].label}
          </button>
        ))}
      </div>

      <Crossfade id={status === 'loading' ? 'load' : status === 'error' ? 'error' : items.length === 0 ? 'empty' : 'rows'}>
        {status === 'loading' ? (
          <TrackersSkeleton variant="cards" />
        ) : status === 'error' ? (
          <div className="empty">
            <p className="muted">Couldn’t reach the AppView. Try again shortly.</p>
          </div>
        ) : items.length === 0 ? (
          <div className="empty">
            <p className="muted">{search ? 'No trackers match your search.' : 'No public trackers to show yet.'}</p>
          </div>
        ) : (
          <div className="tracker-grid">
            {items.map((it) => (
              <DiscoverTrackerCard key={it.uri} item={it} />
            ))}
          </div>
        )}
      </Crossfade>
    </div>
  )
}
