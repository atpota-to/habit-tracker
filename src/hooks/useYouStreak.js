import { useMemo } from 'react'
import { useCheckinConfig, useCheckinOccurrences } from '../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../state/checkinDevice.js'
import { useMinute } from './useMinute.js'
import { yourStreak } from '../utils/youSettings.js'

/**
 * Your current check-in streak for You's level card: the longest current
 * one across your check-ins (`utils/youSettings.js#yourStreak`, the same rule
 * a profile uses), `{ length, unit }` or null, re-read each minute so it
 * turns over at midnight. This device's times close yesterday's occurrence,
 * as on Home.
 */
export function useYouStreak() {
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const device = useCheckinDevice()
  const now = useMinute()
  const day = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}-${now.getHours()}`
  return useMemo(
    () => yourStreak(config?.value, records, now, (id) => deviceSettingsFor(id)),
    // `device` is the snapshot deviceSettingsFor reads; the hour key is enough
    // to turn the streak over (an evening closing, midnight).
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [config, records, device, day],
  )
}

export default useYouStreak
