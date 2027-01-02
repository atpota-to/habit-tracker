// What this device knows of the free limits and of this account's support (D-43),
// and which challenges are over. The rules are utils/limits.js's; the tracker
// store applies them to every state it sets, and this module imports nothing of
// that store, so it can.
//
//   tracker-support-<did>  the server's last answer: the limits, whether
//                          support counts, and when it ended
//                          (services/supporterService.js#fetchSupportInfo).
//                          Kept, so the answer holds offline and through a
//                          read that fails. Nothing kept limits nothing.
//
// `over` is the uris of the challenges known to be finished or gone, so a
// tracker made for one counts again (app/effects/LimitsWatcher.jsx). In memory
// only: until they are looked up, a challenge is taken to be running.
import { useSyncExternalStore } from 'react'
import { mayWrite } from './deletionStore.js'
import { cleanReading } from '../utils/limits.js'

export const supportKey = (did) => `tracker-support-${did}`
const NONE = new Set()

let did = null
let snap = { reading: null, over: NONE }
const listeners = new Set()
function emit(next) {
  snap = next
  listeners.forEach((l) => l())
}
export function subscribeLimits(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
export const getLimitsState = () => snap
export const useLimitsState = () => useSyncExternalStore(subscribeLimits, getLimitsState, getLimitsState)

function kept(d) {
  try {
    return cleanReading(JSON.parse(localStorage.getItem(supportKey(d))))
  } catch {
    return null
  }
}

/** The account the store is bound to (null signed out). Says nothing: its caller sets its own state next. */
export function initLimits(didArg) {
  did = didArg || null
  snap = { reading: did ? kept(did) : null, over: NONE }
}

/**
 * An answer the server gave for `didArg`: `{ limits, active, endedAt, via,
 * invites }`.
 * How many friends counted is kept beside it until `keepInvited` moves it on.
 */
export function keepSupportReading(didArg, answer) {
  const reading = cleanReading(answer && { ...answer, invited: answer.invited ?? (didArg === did ? snap.reading?.invited : undefined) })
  if (!didArg || !reading || !mayWrite(didArg)) return
  const raw = JSON.stringify(reading)
  try {
    localStorage.setItem(supportKey(didArg), raw)
  } catch {}
  if (didArg === did && raw !== JSON.stringify(snap.reading)) emit({ ...snap, reading })
}

/** How this account's invited friends stand, once it has been said (app/effects/LimitsWatcher.jsx). */
export function keepInvited(didArg, invited) {
  if (didArg === did && snap.reading && invited) keepSupportReading(didArg, { ...snap.reading, invited })
}

/** Signed out here, or the account taken off this device. */
export function forgetSupportOnDevice(didArg) {
  try {
    localStorage.removeItem(supportKey(didArg))
  } catch {}
}

/** The challenges known to be over, or gone. */
export function setChallengesOver(uris) {
  const next = new Set(uris || [])
  if (next.size === snap.over.size && [...next].every((u) => snap.over.has(u))) return
  emit({ ...snap, over: next.size ? next : NONE })
}
