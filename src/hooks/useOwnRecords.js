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
//
// useOwnGraph(kind): the same four answers for who you follow ('follow') or
// block ('block'), which may count Bluesky's lists too (D-35), so those must
// have been read as well. `fresh`: this session, not another day's copy.
import { blockedDids, getTrackerState, useTrackers } from '../state/trackerStore.js'
import { getSync, useSync } from '../state/syncStore.js'
import { ownRecordsState } from '../utils/ownRecords.js'
import { graphSettings, graphState } from '../utils/bskyGraph.js'

export function useOwnRecords() {
  const store = useTrackers()
  const { online } = useSync()
  return ownRecordsState(store, online)
}

/** The same answer outside React. */
export function ownRecordsNow() {
  return ownRecordsState(getTrackerState(), getSync().online)
}

const graphOfStore = (store, online, kind, fresh) =>
  graphState({ own: ownRecordsState(store, online), settings: graphSettings(store.preferences?.value), held: store.bsky, at: store.bskyAt, failed: store.bskyFailed, online, kind, fresh })

export function useOwnGraph(kind = 'follow', { fresh = false } = {}) {
  const store = useTrackers()
  const { online } = useSync()
  return graphOfStore(store, online, kind, fresh)
}

/** Whether the store's blocks are the whole of who you block, outside React. */
export const ownBlocksKnown = () => graphOfStore(getTrackerState(), getSync().online, 'block', true) === 'known'

export function ownBlockRead() {
  return { blockedDids: blockedDids(), localOutgoing: ownBlocksKnown() }
}

export default useOwnRecords
