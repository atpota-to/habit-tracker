// How far the store's lists of your own social records (the challenges you
// made and joined, your follows, your blocks) can be read as the whole of
// them (pure). An empty list proves nothing about an account the store never
// read: after a failed first load (a new device, cleared storage) it holds no
// participation, no follow and no block, and a screen that took that as fact
// would offer Join on a challenge you are in (and Join rewrites your place in
// it), Follow to someone you follow, or someone you blocked in full. The
// Trackers area's rule, "a failed load is never read as gone"
// (utils/trackerPage.js#missingState), applied to these lists:
//
//   ownRecordsState(store, online)
//     'known'    a load this session came back complete (`loadedAt`), or
//                a snapshot this device painted while offline with no load
//                yet (all it has, and it stands: offline first)
//     'wait'     still loading, or a snapshot whose load is on its way
//     'offline'  nothing to go on until the device is back online
//     'failed'   the load came back with an error, or partial
//
// Only an absence needs this: a participation or a follow the store holds is
// yours whatever the load did.
import { missingState } from './trackerPage.js'

export function ownRecordsState(store = {}, online = true) {
  const why = missingState(store, online)
  if (why === 'gone') return 'known'
  if (why === 'offline' && store.status === 'ready' && !store.settledAt) return 'known'
  return why
}
