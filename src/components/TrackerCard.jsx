import { motion } from 'motion/react'
import TrackerGlyph from './TrackerGlyph.jsx'
import InstrumentTile from './InstrumentTile.jsx'
import { substrateOf, substrateStyle } from '../constants/kinds.js'
import { openDetail } from '../state/uiStore.js'
import { relativeTime, pluralize } from '../utils/format.js'

// The Trackers home LIST-substrate row — a full-width glass row (orb glyph,
// name, one-line latest-entry peek, time on the right). The old multi-substrate
// card gave way to the instrument-panel layout: number/dataset/project render
// as InstrumentTile (this component delegates so existing call sites keep
// working), the hero as HeroInstrument. Logging moved to the hero, Quick Log
// and the detail sheet; the whole row is one tap target into detail.

export default function TrackerCard({ tracker, entries = [] }) {
  if (substrateOf(tracker) !== 'list') return <InstrumentTile tracker={tracker} entries={entries} />
  return <ListRow tracker={tracker} entries={entries} />
}

function ListRow({ tracker, entries }) {
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const last = entries.length ? entries[entries.length - 1] : null
  const peek = last ? last.value?.title || last.value?.choice || last.value?.note || '' : ''

  return (
    <motion.div
      layout
      initial={{ opacity: 0, filter: 'blur(6px)' }}
      animate={{ opacity: 1, filter: 'blur(0px)' }}
      exit={{ opacity: 0, filter: 'blur(4px)' }}
      transition={{ duration: 0.26, ease: [0.22, 1, 0.36, 1] }}
      className={`trow${archived ? ' archived' : ''}`}
      style={substrateStyle('list')}
      onClick={() => openDetail(tracker.uri)}
      role="button"
      tabIndex={0}
      aria-label={`${v.name || 'Untitled'} — open details`}
      onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openDetail(tracker.uri))}
    >
      <div className="trow-orb">
        <TrackerGlyph icon={v.icon} substrate="list" size={18} />
      </div>
      <div className="trow-main">
        <div className="trow-name truncate">{v.name || 'Untitled'}</div>
        <div className="trow-peek">{peek || (last ? '—' : 'No entries yet — tap to add the first one.')}</div>
      </div>
      <div className="trow-meta">
        <span className="trow-time tnum">{last ? relativeTime(last.value?.createdAt) : ''}</span>
        <span className="trow-sub">
          {entries.length > 0 && <span className="tnum">{pluralize(entries.length, 'entry', 'entries')}</span>}
          <span
            className={`vis-dot${v.visibility === 'public' ? ' public' : ''}`}
            title={v.visibility === 'public' ? 'Public' : 'Unlisted'}
          />
        </span>
      </div>
    </motion.div>
  )
}
