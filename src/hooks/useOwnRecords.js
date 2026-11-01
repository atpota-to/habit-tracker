// useOwnRecords(): whether the store's lists of your own social records can
// be read as the whole of them (utils/ownRecords.js#ownRecordsState):
// 'known' | 'wait' | 'offline' | 'failed'. A screen offers Join, Follow or
// "No challenges yet" on an absence only once it is 'known'.
//
// ownBlockRead(): what an AppView read that leaves blocked accounts out takes
// (feedService#loadBlockExclusion and the feeds): your blocks from the store
// as `blockedDids`, and `localOutgoing` only once that list is the whole of
// them. Until then the AppView's rows of who you blocked count too, so a
// failed first load never brings back someone you blocked.
import { blockedDids, getTrackerState, useTrackers } from '../state/trackerStore.js'
import { getSync, useSync } from '../state/syncStore.js'
import { ownRecordsState } from '../utils/ownRecords.js'

// `{ spaces: true }` for a list that holds records kept in spaces (your
// challenges and participations): it also waits while a load folds in a set
// of spaces the last whole load didn't merge (ownRecordsState's `spaces`).
export function useOwnRecords({ spaces = false } = {}) {
  const store = useTrackers()
  const { online } = useSync()
  return ownRecordsState(store, online, { spaces })
}

/** The same answer outside React. */
export function ownRecordsNow({ spaces = false } = {}) {
  return ownRecordsState(getTrackerState(), getSync().online, { spaces })
}

export function ownBlockRead() {
  return { blockedDids: blockedDids(), localOutgoing: ownRecordsNow() === 'known' }
}

export default useOwnRecords
