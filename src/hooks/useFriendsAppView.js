// useFriendsAppView(): how far the Friends and profile screens can trust an
// empty AppView answer (data-map §3.1).
//
//   const av = useFriendsAppView()   // { configured, live, state }
//   markAppViewLive()                // a read came back with something
//
// `!!supabase` only says the AppView is CONFIGURED. Until the consumer is
// deployed every table is empty, which reads exactly like "nobody has done
// anything yet", so an empty answer can't be printed as a fact ("0
// followers", "No public trackers yet") on its own. Any read this session
// that came back with something proves the AppView is live; until then the
// screens hedge ("may still be coming online").
//
// `state`: 'dark' (not configured: say it is coming online), 'unknown'
// (configured, nothing seen yet: hedge), 'live' (an empty answer is true).
import { useSyncExternalStore } from 'react'
import { supabase } from '../services/supabase.js'

let seen = false
const listeners = new Set()

/** Note that an AppView read returned rows. Idempotent. */
export function markAppViewLive() {
  if (seen) return
  seen = true
  listeners.forEach((l) => l())
}

/** Has any AppView read this session returned something? */
export function appViewSeenLive() {
  return seen
}

function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
const read = () => seen

export function useFriendsAppView() {
  const live = useSyncExternalStore(subscribe, read, read)
  const configured = !!supabase
  return { configured, live: configured && live, state: !configured ? 'dark' : live ? 'live' : 'unknown' }
}

export default useFriendsAppView
