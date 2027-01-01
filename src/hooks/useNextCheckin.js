// useNextCheckin() — the check-in that gets the hero now, in the few words
// the shell needs (the sidebar's "6 to go · Start" on pages other than Home,
// and Home's Space shortcut), or null when there is nothing to start.
//
//   { checkin, next, name: 'Evening check-in', text: '6 to go' | 'Next at 8:30 PM'
//     | 'One is waiting', toGo, total, href: '/check-in/evening' }
//
// Ranking, states and the queue are utils/checkin.js (soonestCheckin,
// progressFor); this hook only reads the store slices and this device's
// settings, and re-reads once a minute. Home (P3.1) draws the full hero from
// the same model.
//
// Last night's occurrences let go on Home (D1b "Let it go", this device's
// list in state/checkinDevice.js) read as finished here, as they do on Home,
// so the sidebar never offers one back.
import { useMemo } from 'react'
import { useCheckinConfig, useCheckinOccurrences, useTrackers } from '../state/trackerStore.js'
import { deviceSettingsFor, laterFor, letGoSet, useCheckinDevice } from '../state/checkinDevice.js'
import { progressFor, soonestCheckin } from '../utils/checkin.js'
import { clockTime } from '../utils/timeOfDay.js'
import { withLetGo } from '../utils/homeLetGo.js'
import { dueSoon } from '../utils/homeModel.js'
import { useMinute } from './useMinute.js'
import { useReader } from './useReader.js'

/** The words for the next check-in, pure: null when there is nothing to start. */
export function nextCheckinSummary(config, devices, records, trackers, entriesByTracker, now, later = () => []) {
  const top = soonestCheckin(config, devices, records, now)
  if (!top?.next) return null
  const { checkin, next } = top
  const progress = progressFor(checkin, next.record || null, trackers, entriesByTracker, later(checkin.id, next.date), next.date)
  if (!progress.toGo) return null
  let text = `${progress.toGo} to go`
  // Within the hour a set time reads as due, as Home's hero says it
  // (utils/homeModel.js#dueSoon): "6 to go" at 20:20 for 20:30.
  if (next.state === 'upcoming' && !dueSoon(checkin, next, now)) {
    const at = next.at instanceof Date && !Number.isNaN(next.at.getTime()) ? next.at : null
    text = at ? `Next at ${clockTime(at)}` : 'Not yet'
  } else if (next.state === 'waiting') text = 'One is waiting'
  return {
    checkin,
    next,
    name: `${checkin.name || 'Your'} check-in`,
    text,
    toGo: progress.toGo,
    total: progress.total,
    href: `/check-in/${encodeURIComponent(checkin.id)}`,
  }
}

export function useNextCheckin() {
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const { trackers, entriesByTracker } = useTrackers()
  const device = useCheckinDevice()
  const now = useMinute()
  const reader = useReader()
  return useMemo(
    () => nextCheckinSummary(config, (id) => deviceSettingsFor(id), withLetGo(records, letGoSet(device), now), trackers, entriesByTracker, now, laterFor),
    // `device` is the snapshot deviceSettingsFor and laterFor read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [config, records, trackers, entriesByTracker, device, now, reader],
  )
}

export default useNextCheckin
