import { Activity, Check } from 'lucide-react'
import TrackerGlyph from './TrackerGlyph.jsx'
import { openLog } from '../state/uiStore.js'
import { substrateStyle } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, formatCompact, dayLabel, timeLabel, pluralize } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { buildFeed } from '../utils/feed.js'

// List + Dataset entries render their text as the row payload (no value badge).
const isTextPayload = (item) => item.substrate === 'list' || item.substrate === 'dataset'

function subText(item) {
  if (item.type === 'milestone') return `Milestone · ${item.title}`
  if (isTextPayload(item)) {
    if (item.choice) return item.choice
    return [item.title, item.note].filter(Boolean).join(' — ') || (item.substrate === 'dataset' ? 'Added a row' : 'Wrote an entry')
  }
  if (item.substrate === 'time') return item.choice || item.note || 'Tracked'
  if (item.note) return item.note
  if (item.substrate === 'number' && item.inputMethod === 'toggle') return item.value >= 1 ? 'Kept' : 'Missed'
  return 'Logged'
}

function ValueBadge({ item }) {
  if (item.type === 'milestone') {
    return (
      <span className="feed-val success">
        <Check size={13} strokeWidth={3} /> Done
      </span>
    )
  }
  if (item.substrate === 'time') {
    return <span className="feed-val">{formatDuration(item.value || 0)}</span>
  }
  if (item.substrate !== 'number') return null // the entry's text/rows ARE the payload
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? <span className="feed-val success">Kept</span> : <span className="feed-val miss">Missed</span>
  }
  // Compact so a big value ("1,234,567 km") doesn't grow an un-shrinkable chip
  // that squeezes the entry name to nothing on a narrow row.
  const n = formatCompact(Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000)
  return (
    <span className="feed-val">
      {n}
      {item.unit ? ` ${item.unit}` : ''}
    </span>
  )
}

function FeedRow({ item }) {
  const onKey = (e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openLog(item))
  return (
    <div className="feed-row" style={substrateStyle(item.substrate)} onClick={() => openLog(item)} onKeyDown={onKey} role="button" tabIndex={0}>
      <div className="feed-row-icon">
        <TrackerGlyph icon={item.icon} substrate={item.substrate} size={17} />
      </div>
      <div className="feed-row-main">
        <div className="feed-row-title">{item.name}</div>
        <div className={`feed-row-sub${isTextPayload(item) ? ' feed-row-sub-text' : ''}`}>{subText(item)}</div>
      </div>
      <ValueBadge item={item} />
      <div className="feed-row-time">{timeLabel(item.createdAt)}</div>
    </div>
  )
}

// Renders the day-grouped activity timeline for a set of trackers + entries.
// `emptyHint` customizes the empty-state copy per surface.
export default function FeedTimeline({ trackers, entriesByTracker, emptyHint }) {
  const groups = buildFeed(trackers, entriesByTracker)

  if (groups.length === 0) {
    return (
      <div className="empty fade-in">
        <div className="empty-icon">
          <Activity size={24} />
        </div>
        <h3>Nothing logged yet</h3>
        <p className="muted" style={{ marginTop: 6 }}>
          {emptyHint || 'Your tracking entries will appear here as a timeline.'}
        </p>
      </div>
    )
  }

  return (
    <div className="feed fade-in">
      {groups.map((g) => (
        <div className="feed-day" key={g.date}>
          <div className="feed-day-label">
            {dayLabel(g.date)} <span className="dim">· {pluralize(g.items.length, 'entry', 'entries')}</span>
          </div>
          <div className="feed-day-rows">
            {g.items.map((it) => (
              <FeedRow key={it.id} item={it} />
            ))}
          </div>
        </div>
      ))}
    </div>
  )
}
