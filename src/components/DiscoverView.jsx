import { useEffect, useState } from 'react'
import { Search, X } from 'lucide-react'
import DiscoverTrackerCard from './DiscoverTrackerCard.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import { List } from './grain/Row.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'
import Banner from './grain/Banner.jsx'
import { SUBSTRATE_ORDER, SUBSTRATE_META } from '../constants/kinds.js'
import { loadDiscoverTrackers, isDiscoveryConfigured } from '../services/discoveryService.js'

const FILTERS = ['all', ...SUBSTRATE_ORDER]

// Public trackers other people made. GRAIN: a search row, a chip strip of
// substrates, and a hairline list of rows — no grid of cards.
export default function DiscoverView({ sort = 'popular' }) {
  const [kind, setKind] = useState('all')
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState('loading')
  const [items, setItems] = useState([])
  const [configured, setConfigured] = useState(isDiscoveryConfigured())

  useEffect(() => {
    let cancelled = false
    setStatus('loading')
    const t = setTimeout(
      () => {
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
      },
      search ? 250 : 0,
    ) // debounce typing
    return () => {
      cancelled = true
      clearTimeout(t)
    }
  }, [kind, sort, search])

  if (!configured) {
    return (
      <EmptyState label="Discovery is coming online">
        Once the community AppView is live you’ll browse public trackers here and save any of them to your own list in
        one tap.
      </EmptyState>
    )
  }

  return (
    <>
      <div className="g-search g-mt-4">
        <Search size={16} aria-hidden="true" />
        <input
          className="g-search-in"
          type="search"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search public trackers"
          aria-label="Search public trackers"
        />
        {search && (
          <Btn iconOnly variant="quiet" icon={<X size={14} />} ariaLabel="Clear search" onClick={() => setSearch('')} />
        )}
      </div>

      <ChipStrip>
        {FILTERS.map((f) => (
          <Chip key={f} selected={kind === f} onClick={() => setKind(f)}>
            {f === 'all' ? 'All' : SUBSTRATE_META[f].label}
          </Chip>
        ))}
      </ChipStrip>

      {status === 'loading' ? (
        <SkeletonRows rows={6} units={2} />
      ) : status === 'error' ? (
        <Banner tone="err">Couldn’t reach the AppView. Try again shortly.</Banner>
      ) : items.length === 0 ? (
        <EmptyState label="Nothing here yet">
          {search ? 'No trackers match your search.' : 'No public trackers to show yet.'}
        </EmptyState>
      ) : (
        <List>
          {items.map((it) => (
            <DiscoverTrackerCard key={it.uri} item={it} />
          ))}
        </List>
      )}
    </>
  )
}
