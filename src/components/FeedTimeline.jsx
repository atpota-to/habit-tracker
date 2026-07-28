import Row, { List } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import EmptyState from './grain/EmptyState.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import { openLog } from '../state/uiStore.js'
import { fromStored } from '../utils/scale.js'
import { formatReading, dayLabel, timeLabel, pluralize } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { buildFeed } from '../utils/feed.js'

// List + Dataset entries carry their words as the payload — the text is the
// thing that happened, so it takes the ink line and the tracker becomes the sub.
const isTextPayload = (item) => item.substrate === 'list' || item.substrate === 'dataset'

// The words (or the status) an entry reads as.
function subText(item) {
  if (item.type === 'milestone') return `Milestone · ${item.title}`
  if (isTextPayload(item)) {
    if (item.choice) return item.choice
    return (
      [item.title, item.note].filter(Boolean).join(' — ') ||
      (item.substrate === 'dataset' ? 'Added a row' : 'Wrote an entry')
    )
  }
  if (item.substrate === 'time') return item.choice || item.note || 'Tracked'
  if (item.note) return item.note
  if (item.substrate === 'number' && item.inputMethod === 'toggle') return item.value >= 1 ? 'Kept' : 'Missed'
  return 'Logged'
}

// The right-hand reading: a duration, a Kept/Missed word, or the number + unit
// in FULL ("2,000 ml"). A measured reading is never compacted — "2k ml" reads
// as a different number from the one that was logged. Text entries have no
// reading — their words already are one.
function reading(item) {
  if (item.type === 'milestone') return { text: 'Done' }
  if (item.substrate === 'time') return { text: formatDuration(item.value || 0) }
  if (item.substrate !== 'number') return null
  if (item.inputMethod === 'toggle') {
    return item.value >= 1 ? { text: 'Kept' } : { text: 'Missed', quiet: true }
  }
  const real = Math.round(fromStored(item.value || 0, item.scale) * 1000) / 1000
  return { text: formatReading(real, item.unit) }
}

// Renders the day-grouped activity timeline for a set of trackers + entries.
// `emptyHint` customizes the empty-state copy per surface.
//
// GRAIN: one hairline list per day under a caps day label. Every row is 2u —
// it opens the entry — and carries the tracker glyph, the name/words, the
// reading and the clock time. No cards, no substrate tint.
export default function FeedTimeline({ trackers, entriesByTracker, emptyHint }) {
  const groups = buildFeed(trackers, entriesByTracker)

  if (groups.length === 0) {
    return (
      <EmptyState label="Nothing logged yet">
        {emptyHint || 'Your tracking entries will appear here as a timeline.'}
      </EmptyState>
    )
  }

  return (
    <div className="g-fade">
      {groups.map((g) => (
        <Section key={g.date} label={`${dayLabel(g.date)} · ${pluralize(g.items.length, 'entry', 'entries')}`}>
          <List>
            {g.items.map((it) => {
              const r = reading(it)
              const text = isTextPayload(it)
              return (
                <Row key={it.id} units={2} onPress={() => openLog(it)}>
                  <span className="g-row-icon">
                    <TrackerGlyph icon={it.icon} substrate={it.substrate} size={15} />
                  </span>
                  <span className="g-k g-k--stack g-grow g-trunc">
                    <b className="g-trunc">{text ? subText(it) : it.name}</b>
                    <span className="g-sub g-trunc">{text ? it.name : subText(it)}</span>
                  </span>
                  {r && <span className={r.quiet ? 'g-v g-v--q' : 'g-v'}>{r.text}</span>}
                  <span className="g-k g-nowrap">{timeLabel(it.createdAt)}</span>
                </Row>
              )
            })}
          </List>
        </Section>
      ))}
    </div>
  )
}
