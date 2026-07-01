import { useState } from 'react'
import { AnimatePresence } from 'motion/react'
import { Plus, LayoutGrid, FolderPlus, Pencil } from 'lucide-react'
import { useTrackers, refresh } from '../state/trackerStore.js'
import { openCreate, openFolder } from '../state/uiStore.js'
import { KIND_ORDER, KIND_META } from '../constants/kinds.js'
import TrackerCard from './TrackerCard.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'

const FILTERS = ['all', ...KIND_ORDER]

export default function TrackersView() {
  const { status, trackers, entriesByTracker, folders } = useTrackers()
  const [filter, setFilter] = useState('all')
  const [folderUri, setFolderUri] = useState(null)

  const active = trackers.filter((t) => !t.value?.archivedAt)
  const selectedFolder = folders.find((f) => f.uri === folderUri) || null
  const memberSet = selectedFolder ? new Set(selectedFolder.value?.members || []) : null

  const visible = active.filter(
    (t) => (filter === 'all' || t.kind === filter) && (!memberSet || memberSet.has(t.uri)),
  )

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
        <>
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
                  <TrackerGlyph icon={f.value?.icon} kind="project" size={13} />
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
                style={f !== 'all' ? { '--k': KIND_META[f].color } : undefined}
              >
                {f === 'all' ? 'All' : KIND_META[f].label}
              </button>
            ))}
          </div>
        </>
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
          {selectedFolder ? (
            <>
              <p className="muted" style={{ marginBottom: 14 }}>This folder is empty.</p>
              <button className="btn" onClick={() => openFolder(selectedFolder.uri)}>
                <Plus size={16} /> Add trackers
              </button>
            </>
          ) : (
            <p className="muted">No {KIND_META[filter]?.label.toLowerCase()} trackers.</p>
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
    </div>
  )
}
