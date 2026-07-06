import { useState, useEffect } from 'react'
import { Check, Trash2, ArrowUpRight } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { SUBSTRATE_META, substrateStyle, substrateOf, inputMethodOf } from '../constants/kinds.js'
import { useTrackers, clearDay, toggleMilestone, deleteListEntry, deleteRow, deleteTimeEntry } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { fromStored } from '../utils/scale.js'
import { formatDuration } from '../utils/duration.js'
import { formatNum, dayLabel, timeLabel } from '../utils/format.js'

const round3 = (n) => Math.round(n * 1000) / 1000

// Renders the logged value the way the timeline does: a milestone completion, a
// toggle Done/Missed, a Time session's duration, or a formatted numeric
// datapoint. List/Dataset entries have no value chip — their text / fields
// below are the payload.
function ValueBadge({ isMilestone, substrate, input, value, scale, unit }) {
  if (isMilestone) {
    return (
      <span className="feed-val success">
        <Check size={13} strokeWidth={3} /> Done
      </span>
    )
  }
  if (substrate === 'time') return <span className="feed-val">{formatDuration(value || 0)}</span>
  if (substrate === 'list' || substrate === 'dataset') return null
  if (input === 'toggle') {
    return value >= 1 ? <span className="feed-val success">Done</span> : <span className="feed-val miss">Missed</span>
  }
  const n = formatNum(round3(fromStored(value || 0, scale)))
  return (
    <span className="feed-val">
      {n}
      {unit ? ` ${unit}` : ''}
    </span>
  )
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

  return (
    <Sheet open={open} onClose={onClose} title="Log">
      <div className="stack gap-16" style={substrateStyle(substrate)}>
        <div className="detail-hero">
          <div className="tcard-icon">
            <TrackerGlyph icon={item.icon} substrate={substrate} size={22} />
          </div>
          <div className="grow">
            <div className="strong">{item.name}</div>
            <div className="tcard-kind">{SUBSTRATE_META[substrate]?.label || 'Tracker'}</div>
          </div>
          <ValueBadge isMilestone={isMilestone} substrate={substrate} input={input} value={value} scale={scale} unit={unit} />
        </div>

        <div className="log-detail-meta">
          <div className="row spread">
            <span className="small muted">When</span>
            <span className="small strong">
              {dayLabel(item.date)}
              {item.createdAt ? ` · ${timeLabel(item.createdAt)}` : ''}
            </span>
          </div>
          <div className="row spread">
            <span className="small muted">{isMilestone ? 'Milestone' : 'Entry'}</span>
            <span className="small strong">{entryLabel}</span>
          </div>
          {substrate === 'time' && startedAt && (
            <div className="row spread">
              <span className="small muted">Session</span>
              <span className="small strong tnum">
                {timeLabel(startedAt)}–{timeLabel(endedAt || startedAt)}
              </span>
            </div>
          )}
          {substrate === 'time' && choice && (
            <div className="row spread">
              <span className="small muted">Category</span>
              <span className="chip choice-chip">{choice}</span>
            </div>
          )}
          {note && (
            <p className="small secondary" style={{ marginTop: 2, whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>
              {note}
            </p>
          )}
          {isTid && <EntryImages did={session?.did} images={(liveEntry ? liveEntry.value?.images : item.images) || []} />}
        </div>

        <button className="btn btn-block" onClick={openTracker}>
          <ArrowUpRight size={16} /> Open tracker
        </button>

        {!confirm ? (
          <button className="btn btn-block danger-text" onClick={() => setConfirm(true)}>
            <Trash2 size={16} /> {isMilestone ? 'Remove completion' : substrate === 'time' ? 'Delete session' : 'Delete log'}
          </button>
        ) : (
          <button className="btn btn-block btn-danger" onClick={remove}>
            {isMilestone ? 'Confirm — mark not done' : 'Confirm delete'}
          </button>
        )}
      </div>
    </Sheet>
  )
}
