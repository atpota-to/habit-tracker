import { useEffect, useState } from 'react'
import Sheet from './mt/Sheet.jsx'
import Btn from './mt/Btn.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Line from './mt/log/Line.jsx'
import EntryImages from './EntryImages.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { SUBSTRATE_META, substrateOf, inputMethodOf } from '../constants/kinds.js'
import {
  useTrackers,
  clearDay,
  toggleMilestone,
  deleteListEntry,
  deleteRow,
  deleteTimeEntry,
  restoreEntry,
} from '../state/trackerStore.js'
import { openDetail, openHistory, openLogComposer, openFormComposer, openTimeEntry } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { fromStored } from '../utils/scale.js'
import { formatDuration } from '../utils/duration.js'
import { formatReading, dayLabel, timeLabel } from '../utils/format.js'
import { hhmm } from '../utils/soloBodyView.js'

/**
 * One mark, read up close — MULTITRACK §H ("Log detail: the entry as a Line
 * plus its text and images, Edit · Delete words").
 *
 * The line at the top is the same `Line` the Log draws, so the thing you
 * tapped is the thing you are looking at. Under it the facts as rows, the
 * words as words, the images as squares, and two plain words: Edit (which
 * opens whichever composer owns this substrate) and Delete (two taps — the
 * second one says what it will destroy).
 *
 * Only your OWN logs reach this sheet, so delete is always offered.
 */

const round3 = (n) => Math.round(n * 1000) / 1000

/** The figure the timeline would print for this mark. Empty for list/dataset. */
function readingOf({ isMilestone, substrate, input, value, scale, unit }) {
  if (isMilestone) return 'Done'
  if (substrate === 'time') return formatDuration(value || 0)
  if (substrate === 'list' || substrate === 'dataset') return ''
  if (input === 'toggle') return value >= 1 ? 'Kept' : 'Missed'
  return formatReading(round3(fromStored(value || 0, scale)), unit)
}

export default function LogDetailSheet({ open, item, onClose }) {
  const { session } = useAuth() // this sheet only shows your own logs
  const { trackers, entriesByTracker } = useTrackers()
  const [confirm, setConfirm] = useState(false)
  useEffect(() => setConfirm(false), [item?.id])

  if (!item) return <Sheet open={open} onClose={onClose} scrim={false} title="Entry" />

  const tracker = trackers.find((t) => t.uri === item.uri) || null
  const isMilestone = item.type === 'milestone'
  const substrate = isMilestone ? 'project' : tracker ? substrateOf(tracker) : substrateOf(item)
  const input = tracker ? inputMethodOf(tracker) : null
  // time / list / dataset append many records a day (TID rkey) and are found by
  // rkey; a number track holds one datapoint a day and is found by date.
  const isTid = substrate === 'time' || substrate === 'list' || substrate === 'dataset'
  const v = tracker?.value || {}
  const scale = v.scale ?? item.scale ?? 0
  const unit = v.unit ?? item.unit ?? ''

  // Read the live record so the words reflect any edit since the line was
  // built; fall back to the snapshot the item carries.
  const liveEntry =
    !isMilestone && tracker
      ? (entriesByTracker[tracker.uri] || []).find((e) => (isTid ? e.rkey === item.rkey : e.value?.date === item.date))
      : null
  const value = liveEntry ? liveEntry.value?.value : item.value
  const note = liveEntry ? liveEntry.value?.note : item.note
  const title = liveEntry ? liveEntry.value?.title : item.title
  const choice = liveEntry ? liveEntry.value?.choice : item.choice
  const startedAt = liveEntry?.value?.startedAt
  const endedAt = liveEntry?.value?.endedAt
  const images = (liveEntry ? liveEntry.value?.images : item.images) || []

  const reading = readingOf({ isMilestone, substrate, input, value, scale, unit })
  const words = isMilestone ? item.title : title || note || choice || ''

  const remove = async () => {
    if (!tracker) {
      onClose()
      return
    }
    // The record as it stands, kept BEFORE the delete so the undo can put the
    // same one back (`restoreEntry` re-enqueues the whole value).
    const doomed = liveEntry
    if (isMilestone) await toggleMilestone(tracker, item.milestoneId)
    else if (substrate === 'time') await deleteTimeEntry(tracker, doomed || { rkey: item.rkey })
    else if (substrate === 'list') await deleteListEntry(tracker, doomed || { rkey: item.rkey })
    else if (substrate === 'dataset') await deleteRow(tracker, doomed || { rkey: item.rkey })
    else await clearDay(tracker, item.date)
    if (!isMilestone && isTid && doomed?.value) {
      pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, doomed) })
    }
    onClose()
  }

  // Edit opens whichever surface owns this substrate's writing.
  const edit = () => {
    onClose()
    if (substrate === 'time') openTimeEntry(item.uri, item.rkey)
    else if (substrate === 'list') openLogComposer(item.uri, item.rkey)
    else if (substrate === 'dataset') openFormComposer(item.uri, item.rkey)
    else if (substrate === 'project') openDetail(item.uri)
    else openHistory(item.uri)
  }

  const foot = (
    <>
      <Btn
        variant="text"
        size="s"
        className="mt-sb-neg"
        onClick={() => (confirm ? remove() : setConfirm(true))}
        ariaLabel={isMilestone ? 'Mark this step not done' : 'Delete this entry'}
      >
        {confirm ? (isMilestone ? 'Mark it not done' : 'Delete it for good') : 'Delete'}
      </Btn>
      <Btn onClick={edit}>Edit</Btn>
    </>
  )

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title={isMilestone ? 'Step' : 'Entry'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
      foot={foot}
    >
      <div className="mt-sb-oneline">
        <Line
          time={item.createdAt ? hhmm(item.createdAt) : ''}
          swatch={v.color || null}
          track={item.name}
          entry={reading}
        />
      </div>

      {words ? <p className="mt-copy mt-sb-words">{words}</p> : null}
      {note && note !== words ? <p className="mt-copy mt-sb-words">{note}</p> : null}
      {isTid && images.length ? <EntryImages did={session?.did} images={images} size={96} /> : null}

      <Section label="Detail">
        <Group>
          <Row
            k="When"
            v={`${dayLabel(item.date)}${item.createdAt ? ` · ${timeLabel(item.createdAt)}` : ''}`}
          />
          <Row k="Kind" v={SUBSTRATE_META[substrate]?.label || 'Track'} />
          {substrate === 'time' && startedAt ? (
            <Row k="Session" v={`${timeLabel(startedAt)}–${timeLabel(endedAt || startedAt)}`} />
          ) : null}
          {choice ? <Row k={substrate === 'time' ? 'Category' : 'Choice'} v={choice} /> : null}
        </Group>
      </Section>

      <Section>
        <Group>
          <Row
            k="Track"
            v={item.name}
            t="›"
            onClick={() => {
              onClose()
              openDetail(item.uri)
            }}
            ariaLabel={`Open ${item.name}`}
          />
        </Group>
      </Section>
    </Sheet>
  )
}
