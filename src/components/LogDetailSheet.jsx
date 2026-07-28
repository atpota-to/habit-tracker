import { useState, useEffect } from 'react'
import { Trash2, ArrowUpRight } from 'lucide-react'
import Sheet from './Sheet.jsx'
import EntryImages from './EntryImages.jsx'
import Btn from './grain/Btn.jsx'
import Glyph from './grain/Glyph.jsx'
import Badge from './grain/Badge.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { SUBSTRATE_META, substrateOf, inputMethodOf } from '../constants/kinds.js'
import { useTrackers, clearDay, toggleMilestone, deleteListEntry, deleteRow, deleteTimeEntry } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { fromStored } from '../utils/scale.js'
import { formatDuration } from '../utils/duration.js'
import { formatReading, dayLabel, timeLabel } from '../utils/format.js'

const round3 = (n) => Math.round(n * 1000) / 1000

// The logged value the way the timeline reads it: a milestone completion, a
// toggle Done/Missed, a Time session's duration, or a formatted numeric
// datapoint. List/Dataset entries have no value — their text / fields below are
// the payload.
function valueOf({ isMilestone, substrate, input, value, scale, unit }) {
  if (isMilestone) return { text: 'Done', tone: 'ink' }
  if (substrate === 'time') return { text: formatDuration(value || 0), tone: 'ink' }
  if (substrate === 'list' || substrate === 'dataset') return null
  if (input === 'toggle') return value >= 1 ? { text: 'Done', tone: 'ink' } : { text: 'Missed', tone: 'quiet' }
  return { text: formatReading(round3(fromStored(value || 0, scale)), unit), tone: 'ink' }
}

// Detail for a single activity from your own timeline: the entry (or milestone
// completion), with a one-tap delete and a jump into the full tracker. Only your
// own logs reach this sheet (the Profile timeline is your own repo), so delete is
// always offered.
export default function LogDetailSheet({ open, item, onClose }) {
  const { session } = useAuth() // this sheet only shows your own logs
  const { trackers, entriesByTracker } = useTrackers()
  const [confirm, setConfirm] = useState(false)
  useEffect(() => setConfirm(false), [item?.id])

  if (!item) return <Sheet open={open} onClose={onClose} title="Log" />

  const tracker = trackers.find((t) => t.uri === item.uri) || null
  const isMilestone = item.type === 'milestone'
  const substrate = isMilestone ? 'project' : tracker ? substrateOf(tracker) : substrateOf(item)
  const input = tracker ? inputMethodOf(tracker) : null
  // Time + List + Dataset entries append many records per day (TID rkey) →
  // identified by rkey; Number kinds hold one datapoint per day → by date.
  const isTid = substrate === 'time' || substrate === 'list' || substrate === 'dataset'
  const v = tracker?.value || {}
  const scale = v.scale ?? item.scale ?? 0
  const unit = v.unit ?? item.unit ?? ''

  // Read the live datapoint so the value/note reflect any edit since the row was
  // built; fall back to the snapshot carried on the item.
  const liveEntry =
    !isMilestone && tracker
      ? (entriesByTracker[tracker.uri] || []).find((e) => (isTid ? e.rkey === item.rkey : e.value?.date === item.date))
      : null
  const value = liveEntry ? liveEntry.value?.value : item.value
  const note = liveEntry ? liveEntry.value?.note : item.note
  const title = liveEntry ? liveEntry.value?.title : item.title
  const choice = liveEntry ? liveEntry.value?.choice : item.choice
  // Session interval — only on the live record (feed items don't carry it).
  const startedAt = liveEntry?.value?.startedAt
  const endedAt = liveEntry?.value?.endedAt

  const remove = async () => {
    if (!tracker) {
      onClose()
      return
    }
    if (isMilestone) await toggleMilestone(tracker, item.milestoneId)
    else if (substrate === 'time') await deleteTimeEntry(tracker, liveEntry || { rkey: item.rkey })
    else if (substrate === 'list') await deleteListEntry(tracker, liveEntry || { rkey: item.rkey })
    else if (substrate === 'dataset') await deleteRow(tracker, liveEntry || { rkey: item.rkey })
    else await clearDay(tracker, item.date)
    onClose()
  }

  const openTracker = () => {
    onClose()
    openDetail(item.uri)
  }

  const entryLabel = isMilestone
    ? item.title
    : substrate === 'time'
      ? 'Session'
      : isTid
        ? title || (substrate === 'dataset' ? 'Row' : 'Log entry')
        : 'Logged'

  const reading = valueOf({ isMilestone, substrate, input, value, scale, unit })
  const images = (liveEntry ? liveEntry.value?.images : item.images) || []
  // "Entry: Logged" / "Entry: Log entry" / "Entry: Row" are rows that say
  // nothing — a Number datapoint and an untitled list page both got one. Show it
  // only when the entry really carries a name of its own.
  const showEntryRow = isMilestone || (isTid && substrate !== 'time' && !!title)

  // Thumb-first: the two actions used to be stacked full-width buttons at the
  // bottom of the BODY, with the sheet's 60dvh floor leaving blank paper under
  // them. They belong in the footer, on one line, like every other sheet here.
  const footer = (
    <div className="g-inline">
      {confirm ? (
        <>
          <Btn variant="quiet" className="g-grow" onClick={() => setConfirm(false)}>
            Keep
          </Btn>
          <Btn variant="danger" className="g-grow" onClick={remove}>
            {isMilestone ? 'Mark not done' : 'Delete'}
          </Btn>
        </>
      ) : (
        <>
          <Btn
            variant="danger"
            iconOnly
            icon={<Trash2 size={18} />}
            onClick={() => setConfirm(true)}
            ariaLabel={isMilestone ? 'Remove completion' : substrate === 'time' ? 'Delete session' : 'Delete log'}
          />
          <Btn variant="primary" className="g-grow" icon={<ArrowUpRight size={16} />} onClick={openTracker}>
            Open tracker
          </Btn>
        </>
      )}
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title="Log" footer={footer}>
      {/* No top offset here: this body opens on a row run, and a `.g-group`'s own
          top hairline IS the join to the head. Offsetting it drew two parallel
          hairlines 14px apart. */}
      <div className="g-stack">
        <Group>
          <Row units={2} rowClassName="g-row--pe">
            <span className="g-inline">
              {/* An icon-less tracker used to draw an empty hairline square —
                  the Observatory's icon-in-a-box with nothing in it. */}
              {item.icon && <Glyph icon={item.icon} />}
              <span className="g-k g-k--stack g-trunc">
                <b>{item.name}</b>
                <span className="g-sub">{SUBSTRATE_META[substrate]?.label || 'Tracker'}</span>
              </span>
            </span>
            {reading && (
              <span className={reading.tone === 'quiet' ? 'g-v g-v--q' : 'g-v'}>{reading.text}</span>
            )}
          </Row>
        </Group>

        <Section label="Detail">
          <Group>
            <Row
              units={1}
              label="When"
              value={`${dayLabel(item.date)}${item.createdAt ? ` · ${timeLabel(item.createdAt)}` : ''}`}
            />
            {showEntryRow && <Row units={1} label={isMilestone ? 'Milestone' : 'Entry'} value={entryLabel} />}
            {substrate === 'time' && startedAt && (
              <Row units={1} label="Session" value={`${timeLabel(startedAt)}–${timeLabel(endedAt || startedAt)}`} />
            )}
            {substrate === 'time' && choice && (
              <Row units={2} rowClassName="g-row--pe">
                <span className="g-k">Category</span>
                <Badge>{choice}</Badge>
              </Row>
            )}
          </Group>
        </Section>

        {note && (
          <p className="g-lede" style={{ whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>
            {note}
          </p>
        )}
        {isTid && <EntryImages did={session?.did} images={images} />}
      </div>
    </Sheet>
  )
}
