import { useEffect, useState } from 'react'
import {
  clearDay,
  deleteGameSession,
  deleteListEntry,
  deleteRow,
  deleteTimeEntry,
  restoreEntry,
  toggleMilestone,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import {
  openDetail,
  openFormComposer,
  openHistory,
  openLog,
  openLogComposer,
  openScorecard,
  openTimeEntry,
} from '../state/uiStore.js'
import { feedItemFor } from '../utils/homeView.js'
import { substrateOf } from '../constants/kinds.js'

/**
 * Edit · Delete for one logged thing — the words under a selected Log line
 * (`.mt-line-x`) and inside the desktop inspector (docs/multitrack.md §F, §C.2).
 *
 * WORDS, NOT WIDGETS: two text buttons, and Delete asks once in place ("Delete?"
 * → "Yes, delete") rather than opening a dialog. Every write is the store call
 * the substrate already uses — number edits by DATE, everything else by RKEY —
 * and a delete leaves an Undo on the toast, which re-puts the exact record.
 *
 * @param {object} tracker
 * @param {object} [entry]     the live record ({ rkey, value }); absent for an
 *                             aggregate mark or a milestone line
 * @param {object} [item]      the feed row (utils/feed.js), when the caller has one
 * @param {string} [milestoneId]
 * @param {Function} [onEditNumber]  (date) => void — the caller owns a day
 *   editor already (HistorySheet), so Edit seeds THAT with the line's day
 *   instead of opening the history sheet a second time.
 */
export default function LogEntryActions({
  tracker,
  entry = null,
  item = null,
  milestoneId = null,
  onEditNumber = null,
  onDone,
}) {
  const [confirming, setConfirming] = useState(false)
  useEffect(() => setConfirming(false), [entry?.rkey, item?.id, milestoneId])

  if (!tracker) return null
  const substrate = substrateOf(tracker)
  const date = entry?.value?.date || item?.date || null

  const edit = () => {
    if (milestoneId) return openDetail(tracker.uri)
    if (substrate === 'number') {
      if (onEditNumber && date) return onEditNumber(date)
      return openHistory(tracker.uri)
    }
    if (substrate === 'time') return openTimeEntry(tracker.uri, entry?.rkey || null)
    if (substrate === 'game') return openScorecard(tracker.uri, entry?.rkey || null)
    // list + dataset: the composer edits that page / that row in place when it
    // is handed the rkey (state/uiStore.js); with no rkey to edit, the
    // log-detail sheet reads the record and carries its own Edit path.
    if (entry?.rkey && substrate === 'list') return openLogComposer(tracker.uri, entry.rkey)
    if (entry?.rkey && substrate === 'dataset') return openFormComposer(tracker.uri, entry.rkey)
    const it = item || feedItemFor(tracker, entry)
    return it ? openLog(it) : openDetail(tracker.uri)
  }

  const remove = async () => {
    setConfirming(false)
    if (milestoneId) {
      await toggleMilestone(tracker, milestoneId)
      if (onDone) onDone()
      return
    }
    if (!entry) return
    if (substrate === 'number') await clearDay(tracker, date)
    else if (substrate === 'time') await deleteTimeEntry(tracker, entry)
    else if (substrate === 'list') await deleteListEntry(tracker, entry)
    else if (substrate === 'dataset') await deleteRow(tracker, entry)
    else if (substrate === 'game') await deleteGameSession(tracker, entry)
    else return
    pushToast('Entry deleted', 'info', 6000, {
      label: 'Undo',
      onAction: () => restoreEntry(tracker, entry),
    })
    if (onDone) onDone()
  }

  const canRemove = !!entry || !!milestoneId

  return (
    <>
      <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={edit}>
        Edit
      </button>
      {canRemove ? (
        confirming ? (
          <>
            <button type="button" className="mt-btn mt-btn--text mt-btn--s mt-neg" onClick={remove}>
              Yes, delete
            </button>
            <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={() => setConfirming(false)}>
              Keep it
            </button>
          </>
        ) : (
          <button
            type="button"
            className="mt-btn mt-btn--text mt-btn--s"
            onClick={() => setConfirming(true)}
            aria-label={milestoneId ? 'Undo this step' : `Delete this entry${date ? ` from ${date}` : ''}`}
          >
            {milestoneId ? 'Undo the step' : 'Delete?'}
          </button>
        )
      ) : null}
    </>
  )
}
