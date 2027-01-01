// Queued writes that may leave in one request (com.atproto.repo.applyWrites),
// where the drain sends each in one of its own: the entries of a tracker that
// was deleted, and the days an import brought in. A tracker of three years is a
// thousand of them, so as many round trips, minutes in which the app had to
// stay open.
//
// Only what nothing else waits for and nothing is decided by: a public entry's
// delete, and the put of a day the import had seen nothing of (`fresh`), in the
// order they were queued. Never a write into a space, one a private part
// follows (trackerStore#partFollows), nor a clock's, a check-in's or a form
// row's put. The rest of what the drain keeps apart (one left without a clear
// answer, one another tab has sent or queued over) it leaves out itself
// (trackerStore#togetherFrom).
//
// The host does all of them or none, and refuses the lot for one it can't do: a
// delete of a record another device has deleted already, a day that is there
// after all. So anything but a plain yes means one at a time, where each has
// its own answer, as it always had.
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { BATCH, waitForLimit } from '../utils/accountDeletion.js'

/** Fewer than this go one at a time, as ever. */
export const TOGETHER_MIN = 10
// A host reads no more than 150 KB of JSON in a request.
const MOST_BYTES = 100 * 1000
const utf8 = new TextEncoder()

const ACTION = 'com.atproto.repo.applyWrites#'
function actionOf(op) {
  if (!op.id || op.space || op.versions || op.collection !== TRACKER_COLLECTIONS.entry) return null
  if (op.type === 'delete') return 'delete'
  return op.type === 'put' && op.fresh && op.record?.trackerKind === 'number' && op.record.auto === true ? 'create' : null
}
// A put that must find nothing there is a create: over a day that is there after all it is refused, not written.
const writeOf = (op) => ({ $type: ACTION + actionOf(op), collection: op.collection, rkey: op.rkey, ...(op.type === 'put' ? { value: op.record } : {}) })

/** The ops of `ops` from `i` on that could go in one request, each of them one `may` lets. */
export function plainRun(ops, i, may) {
  const action = actionOf(ops[i])
  const run = []
  let bytes = 0
  for (let j = i; action && j < ops.length && run.length < BATCH; j++) {
    if (actionOf(ops[j]) !== action || !may(ops[j])) break
    bytes += utf8.encode(JSON.stringify(writeOf(ops[j]))).length + 1
    if (bytes > MOST_BYTES) break
    run.push(ops[j])
  }
  return run
}

export const writesOf = (run) => run.map(writeOf)

/** Did the host take every one? One that names its results names as many as it was given. */
export const tookAll = (data, run) => !!data && typeof data === 'object' && (!Array.isArray(data.results) || data.results.length === run.length)

/**
 * Does `limit`, what the host last said it still takes of this account's
 * writes, leave room for another request like `run`? Deletes stop at the tenth
 * Delete account leaves (waitForLimit). A create counts for three where a put
 * counts for two, so they stop half way: an import of some years would meet the
 * limit sooner than one at a time, and whatever is logged next would wait an
 * hour with it.
 */
export function hasRoom(limit, run) {
  if (waitForLimit(limit)) return false
  const [all, left] = [Number(limit?.limit), Number(limit?.remaining)]
  return actionOf(run[0]) === 'delete' || !(all > 0) || !Number.isFinite(left) || left >= all / 2
}
