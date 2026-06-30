import { Activity, Check } from 'lucide-react'
import { useTrackers, refresh } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { kindStyle } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, dayLabel, timeLabel, pluralize } from '../utils/format.js'
import KindIcon from './KindIcon.jsx'
import FeedSkeleton from './FeedSkeleton.jsx'

// Flatten entries + project milestone completions into a day-grouped timeline.
function buildFeed(trackers, entriesByTracker) {
  const byUri = Object.fromEntries(trackers.map((t) => [t.uri, t]))
  const items = []

  for (const [uri, list] of Object.entries(entriesByTracker)) {
    const t = byUri[uri]
    if (!t) continue
    for (const e of list || []) {
      const ev = e.value || {}
      if (!ev.date) continue
      items.push({
        id: `${uri}-${ev.date}`,
        type: 'entry',
        uri,
        kind: t.kind,
        name: t.value?.name || 'Untitled',
        date: ev.date,
        createdAt: ev.createdAt || `${ev.date}T12:00:00`,
        value: ev.value,
        scale: t.value?.scale || 0,
        unit: t.value?.unit || '',
      })
    }
  }

  for (const t of trackers) {
    if (t.kind !== 'project') continue
    for (const m of t.value?.milestones || []) {
      if (m.done && m.doneAt) {
        items.push({
          id: `${t.uri}-ms-${m.id}`,
          type: 'milestone',
          uri: t.uri,
          kind: 'project',
          name: t.value?.name || 'Untitled',
          date: m.doneAt.slice(0, 10),
          createdAt: m.doneAt,
          title: m.title,
        })
      }
    }
  }

  items.sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
  const groups = []
  const map = {}
  for (const it of items) {
    if (!map[it.date]) {
      map[it.date] = { date: it.date, items: [] }
      groups.push(map[it.date])
    }
    map[it.date].items.push(it)
  }
  groups.sort((a, b) => b.date.localeCompare(a.date))
  return groups
}

function subText(item) {
  if (item.type === 'milestone') return `Milestone · ${item.title}`
  if (item.kind === 'habit') return item.value === 1 ? 'Marked done' : 'Marked missed'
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
  if (item.kind === 'habit') {
    return item.value === 1 ? <span className="feed-val success">Done</span> : <span className="feed-val miss">Missed</span>
  }
  const n = formatNum(Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000)
  return (
    <span className="feed-val">
      {n}
      {item.unit ? ` ${item.unit}` : ''}
    </span>
  )
}

function FeedRow({ item }) {
  return (
    <div className="feed-row" style={kindStyle(item.kind)} onClick={() => openDetail(item.uri)} role="button" tabIndex={0}>
      <div className="feed-row-icon">
        <KindIcon kind={item.kind} size={17} />
      </div>
      <div className="feed-row-main">
        <div className="feed-row-title">{item.name}</div>
        <div className="feed-row-sub">{subText(item)}</div>
      </div>
      <ValueBadge item={item} />
      <div className="feed-row-time">{timeLabel(item.createdAt)}</div>
    </div>
  )
}

export default function FeedView() {
  const { status, trackers, entriesByTracker } = useTrackers()

  if (status === 'loading' && trackers.length === 0) {
    return (
      <div>
        <div className="page-title">
          <h1>Feed</h1>
        </div>
        <FeedSkeleton />
      </div>
    )
  }

  if (status === 'error' && trackers.length === 0) {
    return (
      <div className="stack">
        <div className="page-title">
          <h1>Feed</h1>
        </div>
        <div className="banner-error">
          Couldn’t load your feed.{' '}
          <button className="linklike" style={{ color: 'inherit', textDecoration: 'underline' }} onClick={refresh}>
            Retry
          </button>
        </div>
      </div>
    )
  }

  const groups = buildFeed(trackers, entriesByTracker)

  return (
    <div>
      <div className="page-title">
        <h1>Feed</h1>
      </div>
      {groups.length === 0 ? (
        <div className="empty fade-in">
          <div className="empty-icon">
            <Activity size={24} />
          </div>
          <h3 style={{ color: 'var(--color-text)' }}>Nothing logged yet</h3>
          <p className="muted" style={{ marginTop: 6 }}>
            Your tracking entries will appear here as a timeline.
          </p>
        </div>
      ) : (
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
      )}
    </div>
  )
}
