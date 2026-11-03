// useHomeModel() binds utils/homeModel.js to the store, this device's check-in
// settings (times, windows, Later, Let go) and a minute clock, for Home (plan
// P3.1 to P3.3). The model is pure; this hook only reads the slices and
// memoises.
//
//   const home = useHomeModel()
//   home.now, home.checkins (homeCheckins), home.soFar, home.newWeek,
//   home.today ({ todo, done, all }), home.ledger (weekLedger props),
//   home.letGo(catchUp) → undo(), home.status, home.counts, home.loadedAt,
//   home.loadedBefore (this device has read the account: a load this session,
//   or the one the snapshot was saved after, which knows the check-ins record)
//
// "Let it go" on last night's leftovers (D1b) stays on this device, as Later
// does (D-2): a card put off for Later is let go by clearing that Later list;
// an occurrence left unfinished is let go by remembering its key in
// state/checkinDevice.js, so it stops asking until noon without writing
// anything to the PDS. The sidebar's next check-in (useNextCheckin) and the
// check-in route read the same list, so all three agree.
import { useCallback, useMemo } from 'react'
import { useAuth } from './useAuth.js'
import { useMinute } from './useMinute.js'
import { useCheckinConfig, useCheckinOccurrences, useCheckinsKnown, usePartsState, useTrackers } from '../state/trackerStore.js'
import { clearLater, deviceSettingsFor, laterFor, letGoSet, setLater, setLetGo, useCheckinDevice } from '../state/checkinDevice.js'
import { substrateOf } from '../constants/kinds.js'
import { trackerPath } from '../app/nav.js'
import { homeCheckins, newWeekReadings, soFarToday, todayTrackers, weekLedger } from '../utils/homeModel.js'
import { useRemindersLive } from './useRemindersLive.js'
import { viewerDid, viewerSystem } from '../utils/units.js'

const hrefFor = (t) => trackerPath(t.uri)

/** How many trackers are live, archived, and live but projects (Home's empty states). */
function countsOf(trackers) {
  const out = { live: 0, archived: 0, projects: 0, projectNames: [] }
  for (const t of trackers || []) {
    if (t.value?.archivedAt) out.archived++
    else {
      out.live++
      if (substrateOf(t) === 'project') {
        out.projects++
        out.projectNames.push(t.value?.name || 'Untitled')
      }
    }
  }
  return out
}

export function useHomeModel() {
  const { session } = useAuth()
  const did = session?.did || null
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const store = useTrackers()
  const { trackers, entriesByTracker, status, loadedAt } = store
  // Whether the private parts are read (D-26): a goal over a private column waits for them.
  const partsState = usePartsState()
  const checkinsKnown = useCheckinsKnown()
  const device = useCheckinDevice()
  const letGoKeys = letGoSet(device)
  const now = useMinute()
  // "This device will remind you" only when a reminder can reach it.
  const flagged = Object.values(device?.checkins || {}).some((d) => d?.remind === true)
  const remindersLive = useRemindersLive(flagged)
  // Who reads the figures, and in which units (D-24, D-25): the store keeps it
  // current before it re-renders, so a change of the Units setting redraws.
  const units = `${viewerSystem()}|${viewerDid() || ''}`

  const model = useMemo(() => {
    const base = { config, records, trackers, entriesByTracker, now, partsState }
    const checkins = homeCheckins({ ...base, deviceFor: deviceSettingsFor, laterFor, letGo: letGoKeys, remindersLive })
    const order = [checkins.hero, checkins.upcoming, ...checkins.others].filter(Boolean).map((d) => d.id)
    return {
      checkins,
      soFar: soFarToday({ ...base, pending: checkins.pending }),
      newWeek: newWeekReadings(base),
      today: todayTrackers(base),
      ledger: weekLedger({ ...base, order, pending: checkins.pending, pendingWord: checkins.pendingWord, hrefFor }),
    }
    // `device` is the snapshot deviceSettingsFor and laterFor read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [config, records, trackers, entriesByTracker, device, letGoKeys, now, remindersLive, units, partsState])

  // Let last night's leftover go: a Later card leaves Later; an unfinished
  // occurrence is remembered as let go on this device. Returns the undo.
  const letGo = useCallback((cu) => {
    if (!cu) return () => {}
    if (cu.reason === 'later') {
      const before = laterFor(cu.id, cu.date)
      const rest = before.filter((u) => !cu.uris.includes(u))
      if (rest.length) cu.uris.forEach((u) => setLater(cu.id, cu.date, u, false))
      else clearLater(cu.id, cu.date)
      return () => before.forEach((u) => setLater(cu.id, cu.date, u, true))
    }
    setLetGo(cu.key, true)
    return () => setLetGo(cu.key, false)
  }, [])

  const counts = useMemo(() => countsOf(trackers), [trackers])
  return { ...model, now, status, did, letGo, counts, loadedAt: loadedAt || null, loadedBefore: !!loadedAt || checkinsKnown, hasTrackers: counts.live > 0 }
}

export default useHomeModel
