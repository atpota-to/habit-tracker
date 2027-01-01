// useTrackerGroups(by) → the Trackers list's and board's groups (plan P4.1,
// P4.2; D-13, D-27): by area (`folder`, the one you get without asking, D-53)
// or by check-in (each check-in with its time and state, then "Not in a
// check-in"). The grouping itself is pure
// (utils/boardGroups.js); this hook reads the store slices (the areas'
// private parts too, so a tracker kept in the personal space draws under its
// area), this device's check-in settings and the minute, and re-derives when
// any changes.
import { useMemo } from 'react'
import { useAreaPartsState, useCheckinConfig, useCheckinOccurrences, useTrackers } from '../state/trackerStore.js'
import { deviceSettingsFor, laterFor, useCheckinDevice } from '../state/checkinDevice.js'
import { DEFAULT_GROUP, checkinGroups, folderGroups } from '../utils/boardGroups.js'
import { useMinute } from './useMinute.js'
import { useReader } from './useReader.js'

/**
 * @param {'checkin' | 'folder'} by
 * @param {{ withEmpty?: boolean }} [opts]  by area: keep an empty area in its place (the list, where areas are made)
 */
export function useTrackerGroups(by = DEFAULT_GROUP, { withEmpty = false } = {}) {
  const store = useTrackers()
  const { trackers, entriesByTracker, folders } = store
  const folderParts = store.folderParts || []
  const partsState = useAreaPartsState()
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const device = useCheckinDevice()
  const now = useMinute()
  const reader = useReader()
  // Private trackers an area holds that aren't here yet: still loading where
  // the parts can be read, else not available on this device.
  const privateRead = !!partsState?.privateRead
  const partsLoading = !!partsState?.reachable && !privateRead
  return useMemo(
    () =>
      by === 'folder'
        ? folderGroups(trackers, folders, { withEmpty, parts: folderParts, privateRead, partsLoading })
        : checkinGroups({ trackers, checkins: config, records, entriesByTracker, now, device: deviceSettingsFor, later: laterFor }),
    // `device` is the snapshot deviceSettingsFor and laterFor read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [by, withEmpty, trackers, entriesByTracker, folders, folderParts, privateRead, partsLoading, config, records, device, now, reader],
  )
}

export default useTrackerGroups
