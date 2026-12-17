import { useEffect, useSyncExternalStore } from 'react'
import { readSupporterSet } from '../services/supporterService.js'
import { supabase } from '../services/supabase.js'

/**
 * Who supports the app, for the supporter badge beside a name (plan P6.15;
 * data-map §3.2 `loadSupporterSet`, §6.12). The badge is public by design
 * (the public `trackerapp_supporters` view, did and status only, sql/027).
 *
 *   const supporters = useSupporterSet(rows.map((r) => r.did))   // a Set
 *   const yes = useIsSupporter(did)
 *   const cached = useIsSupporter(did, { ask: false })   // what is known, never a read
 *   primeSupporters([[did, true], …])   // what a feed read already knows
 *
 * A list asks once for every DID it doesn't know yet (one batched
 * supporterService#readSupporterSet, never one request per row), and DIDs
 * already asked for, or in flight for another list, are not asked again.
 * Answers are kept for the session (refreshed after `TTL_MS`), so a card, a
 * thread and the leaderboard share them. A read that fails (offline, an
 * error answer: readSupporterSet's null) records nothing, so the next list
 * that mounts asks again rather than taking the failure for "not a
 * supporter" for five minutes. Feed items arrive with `actorSupporter`
 * already set (feedService#enrichEntries), so a feed primes the cache with
 * the supporters it found instead of asking; it never primes a false, since
 * that read turns its own failure into one. With no AppView configured
 * nothing is asked and nobody wears the badge.
 */

const TTL_MS = 5 * 60 * 1000
const known = new Map() // did -> { yes, at }
const asking = new Set()
const listeners = new Set()
let version = 0
const bump = () => {
  version++
  listeners.forEach((l) => l())
}
const subscribe = (l) => {
  listeners.add(l)
  return () => listeners.delete(l)
}
const read = () => version

const fresh = (did) => {
  const k = known.get(did)
  return !!k && Date.now() - k.at < TTL_MS
}

/** Remember answers a read already carried: `[[did, bool], …]` or a Map. */
export function primeSupporters(pairs) {
  let changed = false
  for (const [did, yes] of pairs || []) {
    if (!did || typeof yes !== 'boolean') continue
    const k = known.get(did)
    if (k && k.yes === yes) continue
    known.set(did, { yes, at: Date.now() })
    changed = true
  }
  if (changed) bump()
}

/** Ask for every DID not known (or stale) and not already in flight, in one batch. */
export function requestSupporters(dids) {
  if (!supabase) return
  const wanted = [...new Set((dids || []).filter((d) => typeof d === 'string' && d.startsWith('did:')))].filter((d) => !fresh(d) && !asking.has(d))
  if (!wanted.length) return
  wanted.forEach((d) => asking.add(d))
  readSupporterSet(wanted)
    .then((set) => {
      if (!set) return // couldn't ask: unknown, asked again next time
      const at = Date.now()
      for (const d of wanted) known.set(d, { yes: set.has(d), at })
    })
    .catch(() => {})
    .finally(() => {
      wanted.forEach((d) => asking.delete(d))
      bump()
    })
}

/** Does `did` support the app, as far as the app knows (false while unknown)? */
export function isKnownSupporter(did) {
  return !!(did && known.get(did)?.yes)
}

/**
 * The supporters among `dids`, as a Set; asks once for the ones not known.
 * `{ ask: false }` only reads what is already known (a feed card whose own
 * row said no, which may be a failed read, but shouldn't ask per card).
 */
export function useSupporterSet(dids, { ask = true } = {}) {
  useSyncExternalStore(subscribe, read, read)
  const list = (dids || []).filter(Boolean)
  const key = [...new Set(list)].sort().join(',')
  useEffect(() => {
    if (ask && key) requestSupporters(key.split(','))
  }, [key, ask])
  return new Set(list.filter(isKnownSupporter))
}

export function useIsSupporter(did, opts) {
  return useSupporterSet(did ? [did] : [], opts).has(did)
}

/** For checks: forget everything. */
export function resetSupporters() {
  known.clear()
  asking.clear()
  bump()
}
