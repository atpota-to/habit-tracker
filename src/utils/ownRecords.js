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
//
// `spaces` true asks for the lists that hold records kept in spaces (your
// challenges and participations): after a whole load the spaces store may
// name a set of spaces that load didn't merge (your groups' first listing, a
// group joined), and until the load folding it in lands (the store's
// `spacesBehind`) a challenge of yours in one isn't read yet, so it waits,
// says 'failed' once every load settled without merging it (Try again
// loads), or 'offline'. Follows and blocks are never in a space, so they
// don't ask.
import { missingState } from './trackerPage.js'

export function ownRecordsState(store = {}, online = true, { spaces = false } = {}) {
  const why = missingState(store, online)
  if (why === 'gone') {
    if (!spaces || !store.spacesBehind) return 'known'
    if (online === false) return 'offline'
    return store.spacesBehind === 'failed' ? 'failed' : 'wait'
  }
  if (why === 'offline' && store.status === 'ready' && !store.settledAt) return 'known'
  return why
}
