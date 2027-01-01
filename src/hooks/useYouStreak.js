import { useMemo } from 'react'
import { useCheckinConfig, useCheckinOccurrences } from '../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../state/checkinDevice.js'
import { useMinute } from './useMinute.js'
import { yourStreak } from '../utils/youSettings.js'

/**
 * Your current check-in streak for the level card on You’s Badges: the longest current
 * one across your check-ins (`utils/youSettings.js#yourStreak`, the same rule
 * a profile uses), `{ length, unit }` or null, re-read each minute so it
 * turns over at midnight, and when yesterday's occurrence closes, which this
 * device's times say and may be inside the hour, as on Home.
 */
export function useYouStreak() {
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const device = useCheckinDevice()
  const now = useMinute()
  return useMemo(
    () => yourStreak(config?.value, records, now, (id) => deviceSettingsFor(id)),
    // `device` is the snapshot deviceSettingsFor reads.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [config, records, device, now],
  )
}

export default useYouStreak
