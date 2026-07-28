import { useState, useEffect } from 'react'
import { ChevronDown } from 'lucide-react'
import Row, { List } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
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

// The words (or the status) an entry reads as. Returns '' when there is nothing
// to add: the row already carries the tracker's name, its reading and its clock
// time, so "Logged" / "Kept" / "Tracked" underneath was a filler word repeated
// straight down the column beside a value that already said it.
function subText(item) {
  if (item.type === 'milestone') return `Milestone · ${item.title}`
  if (isTextPayload(item)) {
    if (item.choice) return item.choice
    return (
      [item.title, item.note].filter(Boolean).join(' — ') ||
      (item.substrate === 'dataset' ? 'Added a row' : 'Wrote an entry')
    )
  }
  if (item.substrate === 'time') return item.choice || item.note || ''
  return item.note || ''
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
// PAGINATED, like the Feed tab. Unbounded, this rendered every entry ever
// logged: 156 rows in a 10,220px section, a page 11,406px tall — 13.5 phone
// screens of history the moment you open your own profile, with no control to
// stop it. `pageSize` rows are drawn and the rest sit behind the same "Show
// older activity" button FeedView uses. `null` restores the unbounded list.
//
// GRAIN: one hairline list per day under a caps day label. Every row is 2u —
// it opens the entry — and carries the tracker glyph, the name/words, the
// reading and the clock time. No cards, no substrate tint.
export default function FeedTimeline({ trackers, entriesByTracker, emptyHint, pageSize = null }) {
  const all = buildFeed(trackers, entriesByTracker)
  const [shown, setShown] = useState(pageSize || Infinity)

  // Only a change of page size (not a store tick) resets the window — the array
  // identity of `trackers` changes on every optimistic mutation, and resetting
  // on that would snap a reader back to the top mid-scroll.
  useEffect(() => setShown(pageSize || Infinity), [pageSize])

  // Take whole day-groups until the row budget runs out, so a day is never cut
  // in half under its own "· 8 entries" head.
  let budget = shown
  const groups = []
  let remaining = 0
  for (const g of all) {
    if (budget <= 0) {
      remaining += g.items.length
      continue
    }
    groups.push(g)
    budget -= g.items.length
  }

  if (all.length === 0) {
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
              const sub = text ? it.name : subText(it)
              return (
                <Row key={it.id} units={2} onPress={() => openLog(it)}>
                  <span className="g-row-icon">
                    <TrackerGlyph icon={it.icon} substrate={it.substrate} size={15} />
                  </span>
                  <span className="g-k g-k--stack g-grow g-trunc">
                    <b className="g-trunc">{text ? subText(it) : it.name}</b>
                    {sub && <span className="g-sub g-trunc">{sub}</span>}
                  </span>
                  {r && <span className={r.quiet ? 'g-v g-v--q' : 'g-v'}>{r.text}</span>}
                  {/* `flex: none` because `.g-row > .g-k` is `flex: 1 1 auto`:
                      as a second .g-k this clock shared the row's slack with
                      the label and got squeezed to "2…" beside a long list
                      entry. The time is fixed-width; only the words may shrink. */}
                  <span className="g-k g-nowrap" style={{ flex: 'none' }}>
                    {timeLabel(it.createdAt)}
                  </span>
                </Row>
              )
            })}
          </List>
        </Section>
      ))}

      {remaining > 0 && (
        <div className="g-mt-4">
          <Btn block icon={<ChevronDown size={16} />} onClick={() => setShown((s) => s + (pageSize || 30))}>
            Show older activity
          </Btn>
        </div>
      )}
    </div>
  )
}
