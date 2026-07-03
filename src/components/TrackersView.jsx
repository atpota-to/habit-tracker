import { useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { Plus, LayoutGrid, FolderPlus, Pencil, Sparkles, Search, X, Archive, ChevronDown, ChevronRight, SlidersHorizontal } from 'lucide-react'
import { useTrackers, refresh } from '../state/trackerStore.js'
import { openCreate, openFolder } from '../state/uiStore.js'
import { openOnboarding } from '../state/onboardingStore.js'
import { SUBSTRATE_ORDER, SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import TrackerCard from './TrackerCard.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import PullToRefresh from './PullToRefresh.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import Segmented from './Segmented.jsx'
import DiscoverView from './DiscoverView.jsx'
import { isDiscoveryConfigured } from '../services/discoveryService.js'

const FILTERS = ['all', ...SUBSTRATE_ORDER]

// Skeleton→content crossfade: the skeleton fades out, the real content fades and
// rises gently in — no abrupt swap. The <AnimatePresence initial={false}> means a
// cache-warm open (content shown immediately) does NOT animate; only the
// loading→loaded swap does. easeOutExpo-ish curve matches the sheet transitions.
const RISE = {
  initial: { opacity: 0, y: 8 },
  animate: { opacity: 1, y: 0 },
  exit: { opacity: 0 },
  transition: { duration: 0.3, ease: [0.22, 1, 0.36, 1] },
}

// Collapsible toolbar panel (search / filters) reveal.
const PANEL = {
  initial: { opacity: 0, y: -6 },
  animate: { opacity: 1, y: 0 },
  exit: { opacity: 0, y: -6 },
  transition: { duration: 0.2, ease: [0.22, 1, 0.36, 1] },
}

export default function TrackersView() {
  const { status, trackers, entriesByTracker, folders } = useTrackers()
  const [filter, setFilter] = useState('all')
  const [folderUri, setFolderUri] = useState(null)
  const [tab, setTab] = useState('mine')
  const [query, setQuery] = useState('')
  const [showArchived, setShowArchived] = useState(false)
  const [discoverSort, setDiscoverSort] = useState('popular')
  const [searchOpen, setSearchOpen] = useState(false)
  const [filterOpen, setFilterOpen] = useState(false)

  // Search + folder/substrate filters collapse behind two icons on the Mine/Discover
  // row, so the header is a single compact toolbar until you reach for a tool. A dot
  // on the filter icon flags that a non-default filter is quietly applied.
  const filterActive = filter !== 'all' || !!folderUri
  const closeSearch = () => {
    setSearchOpen(false)
    setQuery('')
  }
  const toolbar = (
    <div className="trk-toolbar">
      <Segmented
        value={tab}
        onChange={setTab}
        options={[
          { value: 'mine', label: 'Mine' },
          { value: 'discover', label: 'Discover' },
        ]}
      />
      {tab === 'discover' && isDiscoveryConfigured() && (
        <Segmented
          value={discoverSort}
          onChange={setDiscoverSort}
          options={[
            { value: 'popular', label: 'Popular' },
            { value: 'recent', label: 'Recent' },
          ]}
        />
      )}
      {tab === 'mine' && trackers.length > 0 && (
        <div className="trk-tools">
          <button
            className={`btn btn-icon btn-ghost${searchOpen ? ' active' : ''}`}
            onClick={() => (searchOpen ? closeSearch() : setSearchOpen(true))}
            aria-label="Search trackers"
            aria-pressed={searchOpen}
          >
            <Search size={18} />
          </button>
          <button
            className={`btn btn-icon btn-ghost${filterOpen || filterActive ? ' active' : ''}`}
            onClick={() => setFilterOpen((o) => !o)}
            aria-label="Filter trackers"
            aria-pressed={filterOpen}
          >
            <SlidersHorizontal size={18} />
            {filterActive && <span className="trk-filter-dot" aria-hidden="true" />}
          </button>
        </div>
      )}
    </div>
  )

  if (tab === 'discover') {
    return (
      <div>
        <div className="page-title">
          <h1>Trackers</h1>
        </div>
        {toolbar}
        <DiscoverView sort={discoverSort} />
      </div>
    )
  }

  const active = trackers.filter((t) => !t.value?.archivedAt)
  const archived = trackers.filter((t) => !!t.value?.archivedAt)
  const selectedFolder = folders.find((f) => f.uri === folderUri) || null
  const memberSet = selectedFolder ? new Set(selectedFolder.value?.members || []) : null

  const q = query.trim().toLowerCase()
  const matches = (t) =>
    (filter === 'all' || substrateOf(t) === filter) &&
    (!memberSet || memberSet.has(t.uri)) &&
    (!q || String(t.value?.name || '').toLowerCase().includes(q) || String(t.value?.description || '').toLowerCase().includes(q))

  const visible = active.filter(matches)
  const archivedVisible = archived.filter(matches)

  // The store starts at 'idle' and only flips to 'loading'/'ready' once
  // initTrackers runs in Layout's effect — i.e. one render AFTER this view first
  // mounts post-auth. Treat 'idle' as loading too, otherwise that first render
  // falls through to the "No trackers yet" empty state and flashes it (a wrong
  // intermediate view) between the skeleton and the real content.
  const loading = (status === 'idle' || status === 'loading') && trackers.length === 0
  const errored = status === 'error' && trackers.length === 0

  return (
    <PullToRefresh onRefresh={refresh}>
      {/* Title stays put across the swap so only the body crossfades under it. */}
      <div className="page-title">
        <h1>Trackers</h1>
        {!loading && !errored && <span className="count tnum">{active.length}</span>}
      </div>

      {toolbar}

      <AnimatePresence mode="wait" initial={false}>
        {loading ? (
          <motion.div key="loading" animate={{ opacity: 1 }} exit={{ opacity: 0 }} transition={{ duration: 0.16 }}>
            <TrackersSkeleton />
          </motion.div>
        ) : errored ? (
          <motion.div key="error" {...RISE} className="banner-error">
            Couldn’t load your trackers.{' '}
            <button className="linklike linklike-underline" onClick={refresh}>
              Retry
            </button>
          </motion.div>
        ) : (
          <motion.div key="content" {...RISE}>
            {trackers.length > 0 && (
              <AnimatePresence initial={false}>
                {searchOpen && (
                  <motion.div key="search-panel" {...PANEL}>
                    <div className="search-field" style={{ marginBottom: 12 }}>
                      <Search size={16} className="search-icon" />
                      <input
                        className="input"
                        type="search"
                        placeholder="Search trackers"
                        value={query}
                        onChange={(e) => setQuery(e.target.value)}
                        aria-label="Search trackers"
                        autoFocus
                      />
                      {query && (
                        <button className="btn btn-icon btn-ghost search-clear" onClick={() => setQuery('')} aria-label="Clear search">
                          <X size={14} />
                        </button>
                      )}
                    </div>
                  </motion.div>
                )}

                {filterOpen && (
                  <motion.div key="filter-panel" {...PANEL}>
                    <div className="row wrap folder-row">
                      <button className={`chip${!folderUri ? ' chip-active' : ''}`} onClick={() => setFolderUri(null)}>
                        All
                      </button>
                      {folders.map((f) => (
                        <button
                          key={f.uri}
                          className={`chip${folderUri === f.uri ? ' chip-active' : ''}`}
                          onClick={() => setFolderUri(f.uri)}
                        >
                          <span className="chip-glyph">
                            <TrackerGlyph icon={f.value?.icon} substrate="project" size={13} />
                          </span>
                          <span>{f.value?.name || 'Folder'}</span>
                        </button>
                      ))}
                      <button className="chip chip-ghost" onClick={() => openFolder(null)}>
                        <FolderPlus size={13} /> New folder
                      </button>
                      {selectedFolder && (
                        <button className="chip chip-ghost" onClick={() => openFolder(selectedFolder.uri)}>
                          <Pencil size={12} /> Edit
                        </button>
                      )}
                    </div>

                    <div className="row wrap" style={{ gap: 8, marginBottom: 16 }}>
                      {FILTERS.map((f) => (
                        <button
                          key={f}
                          className={`chip${filter === f ? ' chip-active' : ''}`}
                          onClick={() => setFilter(f)}
                          style={f !== 'all' ? { '--k': SUBSTRATE_META[f].color } : undefined}
                        >
                          {f === 'all' ? 'All' : SUBSTRATE_META[f].label}
                        </button>
                      ))}
                      {filterActive && (
                        <button className="chip chip-ghost" onClick={() => { setFilter('all'); setFolderUri(null) }} aria-label="Clear filters">
                          <X size={12} /> Clear
                        </button>
                      )}
                    </div>
                  </motion.div>
                )}
              </AnimatePresence>
            )}

            {trackers.length === 0 ? (
              <div className="empty">
                <div className="empty-icon">
                  <LayoutGrid size={24} />
                </div>
                <h3>No trackers yet</h3>
                <p className="muted" style={{ marginTop: 6, marginBottom: 16 }}>
                  Get a starter set for what you do, or build your own.
                </p>
                <div className="row center" style={{ gap: 8, flexWrap: 'wrap', justifyContent: 'center' }}>
                  <button className="btn btn-primary" onClick={openOnboarding}>
                    <Sparkles size={16} /> Get started
                  </button>
                  <button className="btn" onClick={openCreate}>
                    <Plus size={16} /> New tracker
                  </button>
                </div>
              </div>
            ) : visible.length === 0 ? (
              <div className="empty">
                {archivedVisible.length > 0 ? (
                  <p className="muted">Only archived trackers match — they’re in the Archived section below.</p>
                ) : q ? (
                  <p className="muted">Nothing matches “{query.trim()}”.</p>
                ) : selectedFolder ? (
                  <>
                    <p className="muted" style={{ marginBottom: 14 }}>This folder is empty.</p>
                    <button className="btn" onClick={() => openFolder(selectedFolder.uri)}>
                      <Plus size={16} /> Add trackers
                    </button>
                  </>
                ) : active.length === 0 ? (
                  <p className="muted">Everything is archived — see the Archived section below.</p>
                ) : (
                  <p className="muted">No {SUBSTRATE_META[filter]?.label.toLowerCase()} trackers.</p>
                )}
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

            {/* Archived trackers stay reachable (the detail sheet is the only
                place with Unarchive), collapsed so they don't crowd the grid.
                Auto-expanded when a search only matches archived trackers. */}
            {archivedVisible.length > 0 &&
              (() => {
                const expanded = showArchived || (!!q && visible.length === 0)
                return (
                  <div style={{ marginTop: 20 }}>
                    <button
                      type="button"
                      className="adv-toggle"
                      onClick={() => setShowArchived((o) => !o)}
                      aria-expanded={expanded}
                    >
                      {expanded ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
                      <span className="grow" style={{ textAlign: 'left' }}>
                        <Archive size={13} style={{ verticalAlign: -2, marginRight: 6 }} />
                        Archived
                      </span>
                      <span className="tiny muted tnum">{archivedVisible.length}</span>
                    </button>
                    {expanded && (
                      <div className="tracker-grid" style={{ marginTop: 10 }}>
                        {archivedVisible.map((t) => (
                          <TrackerCard key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                        ))}
                      </div>
                    )}
                  </div>
                )
              })()}
          </motion.div>
        )}
      </AnimatePresence>
    </PullToRefresh>
  )
}
