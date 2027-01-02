// Community challenges (D-81), as this device has read them. The same for
// everyone and for nobody signed in, since they are one account's public
// records: so this store is not keyed by the account in use, and nothing in it
// is anybody's. newsStore.js is the same, for the same account's updates.
//
//   useCommunityStore()            the state: `status`, `challenges` (newest
//                                  first, utils/community.js#communityOf)
//   getCommunity(), subscribeCommunity   the same outside React
//   refreshCommunity({ maxAge })   read them again, unless it was done less
//                                  than `maxAge` ago
//
// Kept on the device (KEY, in utils/accountDeletion.js's list), so the page
// and Notifications have them at once and offline, and a launch asks the host
// at most once an hour (app/effects/NewsSync.jsx). Rule 9: a read that failed
// is 'error' (or 'offline') with nothing held, and leaves what was held with
// `stale` true; 'ready' is only ever said of a read that came back.
import { useSyncExternalStore } from 'react'
import { COMMUNITY_KEPT } from '../constants/community.js'
import { readCommunity } from '../services/communityService.js'
import { communityOf } from '../utils/community.js'

const KEY = 'tracker-community-v1'
const MINUTE = 60 * 1000
export const COMMUNITY_FRESH_MS = 60 * MINUTE
// What one device keeps: a few dozen kilobytes at most.
const KEPT_CHARACTERS = 60 * 1000

const listeners = new Set()
let state = { status: 'idle', challenges: [], at: 0, refreshing: false, stale: false, error: null }
let reading = null

function set(patch) {
  state = { ...state, ...patch }
  listeners.forEach((l) => l())
}
// The same challenges keep the same list, so nothing that reads it does its work again.
const sameList = (was, is) => (was.length === is.length && was.every((c, i) => c.uri === is[i].uri && c.cid && c.cid === is[i].cid) ? was : is)
const isOnline = () => typeof navigator === 'undefined' || navigator.onLine !== false

// ---- this device's copy ---------------------------------------------------------

function read() {
  try {
    const held = JSON.parse(localStorage.getItem(KEY) || 'null')
    const at = Number(held?.at) || 0
    if (!at || !Array.isArray(held.challenges)) return
    state = { ...state, status: 'ready', challenges: communityOf(held.challenges), at: Math.min(at, Date.now()) }
  } catch {
    // Nothing kept, or nothing that reads.
  }
}
function keep() {
  try {
    const challenges = []
    let size = 0
    for (const c of state.challenges.slice(0, COMMUNITY_KEPT)) {
      size += JSON.stringify(c).length
      if (size > KEPT_CHARACTERS && challenges.length) break
      challenges.push(c)
    }
    localStorage.setItem(KEY, JSON.stringify({ at: state.at, challenges }))
  } catch {
    // No room, or no storage: the next launch asks again.
  }
}
if (typeof localStorage !== 'undefined') read()

/**
 * Read them again. Nothing is asked within `maxAge` of the last answer,
 * offline, or while a read is out. Never rejects.
 */
export function refreshCommunity({ maxAge = 0 } = {}) {
  if (reading) return reading
  if (maxAge && state.at && Date.now() - state.at < maxAge) return Promise.resolve(state)
  if (!isOnline()) {
    set(state.at ? { stale: true } : { status: 'offline' })
    return Promise.resolve(state)
  }
  set({ refreshing: true, error: null, ...(state.status === 'ready' ? {} : { status: 'loading' }) })
  reading = readCommunity()
    .then((challenges) => {
      reading = null
      set({ status: 'ready', challenges: sameList(state.challenges, challenges), at: Date.now(), stale: false, refreshing: false })
      keep()
      return state
    })
    .catch((error) => {
      reading = null
      const held = state.at > 0
      set({ status: held ? 'ready' : isOnline() ? 'error' : 'offline', stale: held, refreshing: false, error })
      return state
    })
  return reading
}

export const getCommunity = () => state
export function subscribeCommunity(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
export function useCommunityStore() {
  return useSyncExternalStore(subscribeCommunity, getCommunity)
}
