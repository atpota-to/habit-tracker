// The public records this device deleted this session and hasn't put back
// (at-uris), in memory only.
//
// The store drops a deleted record at once, but the index (the AppView) still
// answers with it until the delete has been sent, heard on the firehose and
// indexed. A surface that lays the index's rows beside the store's (Friends'
// All, a check-in's page opened from a card) asks here, so an entry you
// deleted doesn't stand on as the index's copy of it (utils/friendsFeed.js
// #ownRowGone). An Undo, or logging the same day again, is a put of the same
// record: it is no longer here.
//
//   noteWrites(ops)      the store's enqueue (state/trackerStore.js), for
//                        every write it queues: a delete adds its record, a
//                        put takes it away
//   useDeletedHere()     the set, for a component (replaced, never edited)
//   deletedHere()        the set, outside React
//   resetDeletedHere()   a sign-out or a switch of account
//
// Only what this page deleted: another tab's or another device's delete is
// the index's to say. Nothing in a space (its records never reach the index),
// nothing kept on the device, and so nothing for Delete account to clear.
import { useSyncExternalStore } from 'react'

// A tracker deleted with thousands of entries queues a delete for each; the
// tracker's own address is enough to leave them out, so the oldest may go.
const MAX = 2000

let gone = new Set()
const listeners = new Set()
const EMPTY = new Set()

const uriOf = (op) => (op?.did && op.collection && op.rkey ? `at://${op.did}/${op.collection}/${op.rkey}` : null)

export function noteWrites(ops = []) {
  let next = null
  for (const op of ops || []) {
    if (!op || op.space) continue
    const uri = uriOf(op)
    if (!uri) continue
    const has = (next || gone).has(uri)
    if (op.type === 'delete' ? has : !has) continue
    if (!next) next = new Set(gone)
    if (op.type === 'delete') next.add(uri)
    else next.delete(uri)
  }
  if (!next) return
  while (next.size > MAX) next.delete(next.values().next().value)
  gone = next
  listeners.forEach((l) => l())
}

export function resetDeletedHere() {
  if (!gone.size) return
  gone = new Set()
  listeners.forEach((l) => l())
}

export const deletedHere = () => gone

function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
const serverSnapshot = () => EMPTY

export function useDeletedHere() {
  return useSyncExternalStore(subscribe, deletedHere, serverSnapshot)
}
