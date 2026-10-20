// useTrackerGroups(by) → the Trackers list's and board's groups (plan P4.1,
// P4.2; D-13): by check-in (each check-in with its time and state, then "Not
// in a check-in") or by folder. The grouping itself is pure
// (utils/boardGroups.js); this hook reads the store slices, this device's
// check-in settings and the minute, and re-derives when any changes.
import { useMemo } from 'react'
import { useCheckinConfig, useCheckinOccurrences, useTrackers } from '../state/trackerStore.js'
import { deviceSettingsFor, laterFor, useCheckinDevice } from '../state/checkinDevice.js'
import { checkinGroups, folderGroups } from '../utils/boardGroups.js'
import { useMinute } from './useMinute.js'

/**
 * @param {'checkin' | 'folder'} by
 * @param {{ withEmpty?: boolean }} [opts]  by folder: keep an empty folder in its place (the list, where folders are edited)
 */
export function useTrackerGroups(by = 'checkin', { withEmpty = false } = {}) {
  const { trackers, entriesByTracker, folders } = useTrackers()
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const device = useCheckinDevice()
  const now = useMinute()
  return useMemo(
    () =>
      by === 'folder'
        ? folderGroups(trackers, folders, { withEmpty })
        : checkinGroups({ trackers, checkins: config, records, entriesByTracker, now, device: deviceSettingsFor, later: laterFor }),
    // `device` is the snapshot deviceSettingsFor and laterFor read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [by, withEmpty, trackers, entriesByTracker, folders, config, records, device, now],
  )
}

export default useTrackerGroups
