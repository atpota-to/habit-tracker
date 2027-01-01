import { useMemo } from 'react'
import { usePartsState, useTrackers } from '../state/trackerStore.js'
import { metricLines, rowReading } from '../utils/boardTiles.js'
import { drawnTile } from '../utils/tileViews.js'
import { amountStart, dayEntry, realValue } from '../utils/checkinFlow.js'
import { dayKey } from '../utils/dates.js'
import { formatFixed } from '../utils/format.js'
import { kindOf, previewTracker } from '../utils/trackerForm.js'
import { figureDecimals, isMeasured } from '../utils/figures.js'
import { metricReadsPrivate } from '../utils/fieldPrivacy.js'
import { usePrivatePartsHold } from './usePrivateInputLocks.js'

// Where tonight's check-in card would start (screens/checkin/CardInput.jsx):
// a count on today's figure, an amount on checkinFlow.amountStart; null for
// the rest (their cards show no figure). A measured amount's start is a
// display number already (km or miles), at its unit's places.
function cardStart(kind, t, entries, now) {
  const scale = Math.max(0, Math.min(6, Number(t?.value?.scale) || 0))
  const date = dayKey(now)
  if (kind === 'count') return formatFixed(realValue(t, dayEntry(entries, date)) ?? 0, scale)
  if (kind === 'amount' && isMeasured(t)) return formatFixed(amountStart(t, entries, date) || 0, figureDecimals(t))
  if (kind === 'amount') return formatFixed(amountStart(t, entries, date) || 0, scale)
  return null
}

/**
 * useTrackerSettingsPreview(tracker, draft, changes, entries) → what a
 * tracker's settings preview draws from its own data: `{ tile, subtitle,
 * details, cardValue, tracker }`, the board tile (`tileViews.drawnTile`),
 * the list row's line (`boardTiles.rowReading`), the metric lines under that
 * row (`boardTiles.metricLines`, D-26 B; null when it has none to show, so a
 * tracker without metrics draws the one-line row), the figure the check-in
 * card would open on (a count or an amount; else null) and the tracker
 * itself (its glyph: utils/trackerGlyph.js), of the tracker as Save would
 * leave it (the draft's metrics too), over the entries it already holds. The
 * same figures the board, the list and the check-in show, so the preview
 * never draws a placeholder that reads as one of them; a line reading a
 * private column waits, left out, as in Trackers (P8.3). `changes` is
 * useTrackerSettings's: what the Save would write.
 * null until the tracker and its draft are known.
 */
export function useTrackerSettingsPreview(tracker, draft, changes, entries) {
  const { trackers, entriesByTracker, preferences } = useTrackers()
  // A measured tracker's figures read in the units setting (the store keeps
  // the units viewer current before this renders).
  const units = preferences?.value?.units
  const partsHold = usePrivatePartsHold(tracker, entries)
  const partsState = usePartsState()
  // The figures say today, this week, this month: a load that brings the same
  // records leaves the rest of this as it was.
  const day = new Date().toDateString()
  return useMemo(() => {
    if (!tracker || !draft) return null
    const t = previewTracker(tracker, draft, changes?.fields, changes ? { goal: changes.goal, opened: changes.opened } : {})
    const now = new Date()
    const ctx = { trackers, entriesByTracker, partsState }
    const list = entries || []
    return {
      tile: drawnTile(t, list, { now, ctx }),
      subtitle: rowReading(t, list, { now, ctx }),
      // `entries`, not `list`: entries not loaded yet draw no lines (rule 9).
      details: metricLines(t, entries, { now, wait: partsHold ? (m) => metricReadsPrivate(t, m) : null }),
      cardValue: cardStart(kindOf(draft), t, list, now),
      tracker: t,
    }
    // `units`: the figures read the viewer's system, which the store sets.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker, draft, changes, entries, trackers, entriesByTracker, units, partsHold, partsState, day])
}

export default useTrackerSettingsPreview
