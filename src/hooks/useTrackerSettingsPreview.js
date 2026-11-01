import { useMemo } from 'react'
import { spaceOf, useConnectionNote, useTrackers } from '../state/trackerStore.js'
import { groupRowFor, useSpaces } from '../state/spaceStore.js'
import { previewNoted, previewReadings } from '../screens/tracker/settings/previewReadings.js'
import { amountStart, dayEntry, realValue } from '../utils/checkinFlow.js'
import { dayKey } from '../utils/dates.js'
import { kindOf, previewTracker } from '../utils/trackerForm.js'

// Where tonight's check-in card would start (screens/checkin/CardInput.jsx):
// a count on today's figure, an amount on checkinFlow.amountStart; null for
// the rest (their cards show no figure).
function cardStart(kind, t, entries, now) {
  const scale = Math.max(0, Math.min(6, Number(t?.value?.scale) || 0))
  const date = dayKey(now)
  if (kind === 'count') return (realValue(t, dayEntry(entries, date)) ?? 0).toFixed(scale)
  if (kind === 'amount') return Number(amountStart(t, entries, date) || 0).toFixed(scale)
  return null
}

/**
 * useTrackerSettingsPreview(tracker, draft, fields, entries) → what a
 * tracker's settings preview draws from its own data: `{ tile, subtitle,
 * cardValue, tracker }`, the board tile (`boardTiles.tileModel`), the list
 * row's line (`boardTiles.rowReading`), the figure the check-in card would
 * open on (a count or an amount; else null) and the tracker itself (its
 * glyph: utils/trackerGlyph.js), of the tracker as Save would
 * leave it, over the entries it already holds. The same figures and words
 * the board, the list and the check-in show (screens/tracker/settings
 * /previewReadings.js: its group's row, so a group opened to anyone reads
 * that way, and a connection that isn't counting new ones, which has no
 * figure), so the preview never draws a placeholder that reads as one of
 * them.
 * null until the tracker and its draft are known.
 */
export function useTrackerSettingsPreview(tracker, draft, fields, entries) {
  const { trackers, entriesByTracker } = useTrackers()
  const sp = useSpaces()
  const note = useConnectionNote(tracker?.uri)
  return useMemo(() => {
    if (!tracker || !draft) return null
    const t = previewTracker(tracker, draft, fields)
    const now = new Date()
    const ctx = { trackers, entriesByTracker }
    const list = entries || []
    const space = spaceOf(tracker)
    const group = space ? groupRowFor(space, sp) : null
    const noted = previewNoted(note, tracker.value?.connection, t.value?.connection)
    const { tile, subtitle } = previewReadings(t, list, { now, ctx, group, noted })
    return { tile, subtitle, cardValue: cardStart(kindOf(draft), t, list, now), tracker: t }
  }, [tracker, draft, fields, entries, trackers, entriesByTracker, sp, note])
}

export default useTrackerSettingsPreview
