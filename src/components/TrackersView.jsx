import { useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { Plus, LayoutGrid, FolderPlus, Pencil, Rocket, Search, X, Archive, ChevronDown, ChevronRight, SlidersHorizontal } from 'lucide-react'
import { useTrackers, refresh } from '../state/trackerStore.js'
import { openCreate, openFolder } from '../state/uiStore.js'
import { openOnboarding } from '../state/onboardingStore.js'
import { SUBSTRATE_ORDER, SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { todayValueScaled } from '../utils/metrics.js'
import { hasConnection } from '../utils/connection.js'
import { todayLocalDate } from '../services/trackerService.js'
import PageGreeting from './PageGreeting.jsx'
import HeroInstrument from './HeroInstrument.jsx'
import InstrumentTile from './InstrumentTile.jsx'
import TrackerCard from './TrackerCard.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import PullToRefresh from './PullToRefresh.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import Segmented from './Segmented.jsx'
import DiscoverView from './DiscoverView.jsx'
import { RISE } from './Crossfade.jsx'
import { isDiscoveryConfigured } from '../services/discoveryService.js'

const FILTERS = ['all', ...SUBSTRATE_ORDER]

// Skeleton→content crossfade (shared RISE = FOCUS): the mist fades out and the
// real content resolves into focus — no abrupt swap. The <AnimatePresence
// initial={false}> means a cache-warm open (content shown immediately) does NOT
// animate; only the loading→loaded swap does.

// Collapsible toolbar panel (search / filters) reveal — resolves into focus
// like every other entrance (docs/observatory.md — Motion; no y-slide).
const PANEL = {
  initial: { opacity: 0, filter: 'blur(5px)' },
  animate: { opacity: 1, filter: 'blur(0px)' },
  exit: { opacity: 0, filter: 'blur(4px)' },
  transition: { duration: 0.2, ease: [0.22, 1, 0.36, 1] },
}

// A tracker "keeps" its day when it has real activity today: numbers need a
// positive value (a toggle's explicit 0 is a logged miss, not a keep);
// time/list/dataset count any entry (session/page/row) today. Projects carry
// no daily-shaped expectation, so they sit outside the score entirely.
function keptToday(tracker, entries, todayKey) {
  if (substrateOf(tracker) === 'number') return (todayValueScaled(entries) || 0) > 0
  return (entries || []).some((e) => e.value?.date === todayKey)
}

// The hero heuristic: (a) a number/time tracker whose reach/streak goal is
// still open today, (b) else the most recently logged number/time tracker,
// (c) else the first tracker on the board. Works over the FILTERED list so the
// hero always belongs to what's on screen.
function pickHero(list, entriesByTracker) {
  const candidates = list.filter((t) => ['number', 'time'].includes(substrateOf(t)))
  for (const t of candidates) {
    const st = deriveGoalStatus(t, entriesByTracker[t.uri] || [])
    if ((st.type === 'reach' || st.type === 'streak') && !st.indeterminate && st.met === false) {
      return { tracker: t, reason: 'goal' }
    }
  }
  let best = null
  let bestDate = ''
  for (const t of candidates) {
    const es = entriesByTracker[t.uri] || []
    const last = es.reduce((m, e) => (String(e.value?.date || '') > m ? String(e.value.date) : m), '')
    if (last && last > bestDate) {
      best = t
      bestDate = last
    }
  }
  if (best) return { tracker: best, reason: 'recent' }
  return list.length ? { tracker: list[0], reason: 'first' } : null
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

  // ---- glance zone: the score sentence on the sky ----
  // The denominator counts only trackers the USER can keep today: projects
  // have no daily shape, and connected/auto trackers log themselves (Quick Log
  // classifies them 'hold' for the same reason) — neither may deflate the score.
  const todayKey = todayLocalDate()
  const daily = active.filter((t) => substrateOf(t) !== 'project' && !hasConnection(t))
  const keptCount = daily.filter((t) => keptToday(t, entriesByTracker[t.uri], todayKey)).length
  const hero = pickHero(visible, entriesByTracker)
  const heroName = hero?.tracker.value?.name || 'One'
  const greeting =
    loading || errored ? (
      <>Welcome back.</>
    ) : trackers.length === 0 ? (
      <>
        Let’s <b>get you set up</b>.
      </>
    ) : daily.length === 0 ? (
      <>Nothing on the clock today.</>
    ) : (
      <>
        {keptCount} of {daily.length} kept.
        {hero?.reason === 'goal' && (
          <>
            {' '}
            <b>{heroName}’s short.</b>
          </>
        )}
      </>
    )

  // Search + the substrate filter collapse behind two icons on the Mine/Discover
  // row, so the header is a single compact toolbar until you reach for a tool. A
  // dot on the filter icon flags a hidden non-default filter (the folder choice
  // moved out to the always-visible chip strip, so it doesn't count anymore).
  const filterActive = filter !== 'all'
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
        <PageGreeting>{greeting}</PageGreeting>
        {toolbar}
        <DiscoverView sort={discoverSort} />
      </div>
    )
  }

  // Everything below the hero splits into the tile grid (number/dataset/
  // project) and full-width list rows; the hero is pulled out of both.
  const heroUri = hero?.tracker.uri
  const tiles = visible.filter((t) => t.uri !== heroUri && substrateOf(t) !== 'list')
  const listRows = visible.filter((t) => t.uri !== heroUri && substrateOf(t) === 'list')
  const archivedTiles = archivedVisible.filter((t) => substrateOf(t) !== 'list')
  const archivedRows = archivedVisible.filter((t) => substrateOf(t) === 'list')

  return (
    <PullToRefresh onRefresh={refresh}>
      {/* Greeting stays put across the swap so only the body crossfades under it. */}
      <PageGreeting>{greeting}</PageGreeting>

      {toolbar}

      {/* popLayout = the rack focus: the outgoing mist is popped from the
          layout so the content mounts in place (still blurred) and the two
          overlap — the switch happens out of focus, then sharpens. */}
      <AnimatePresence mode="popLayout" initial={false}>
        {loading ? (
          <motion.div key="loading" animate={{ opacity: 1 }} exit={{ opacity: 0, filter: 'blur(9px)' }} transition={{ duration: 0.3 }}>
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
            {/* Folder chips: always visible (the old filter-panel folder select,
                promoted to a scrollable strip). The count chip rides its end. */}
            {trackers.length > 0 && (
              <div className="trk-strip">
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
                <button className="chip chip-ghost" onClick={() => openFolder(null)} aria-label="New folder">
                  <FolderPlus size={13} />
                </button>
                {selectedFolder && (
                  <button className="chip chip-ghost" onClick={() => openFolder(selectedFolder.uri)}>
                    <Pencil size={12} /> Edit
                  </button>
                )}
                <span className="trk-strip-count tnum">{active.length} trackers</span>
              </div>
            )}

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
                        <button className="chip chip-ghost" onClick={() => setFilter('all')} aria-label="Clear filters">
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
                    <Rocket size={16} /> Get started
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
              <>
                {hero && <HeroInstrument tracker={hero.tracker} entries={entriesByTracker[hero.tracker.uri] || []} />}
                {tiles.length > 0 && (
                  <div className="instr-grid">
                    <AnimatePresence mode="popLayout" initial={false}>
                      {tiles.map((t) => (
                        <InstrumentTile key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                      ))}
                    </AnimatePresence>
                  </div>
                )}
                {listRows.length > 0 && (
                  <div className="trow-list">
                    <AnimatePresence mode="popLayout" initial={false}>
                      {listRows.map((t) => (
                        <TrackerCard key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                      ))}
                    </AnimatePresence>
                  </div>
                )}
              </>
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
                      <div style={{ marginTop: 10 }}>
                        {archivedTiles.length > 0 && (
                          <div className="instr-grid">
                            {archivedTiles.map((t) => (
                              <InstrumentTile key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                            ))}
                          </div>
                        )}
                        {archivedRows.length > 0 && (
                          <div className="trow-list">
                            {archivedRows.map((t) => (
                              <TrackerCard key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                            ))}
                          </div>
                        )}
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
