// useChallengeList(): every challenge you are in or made, for Groups and
// challenges (D12): the ones you created (the store's `challenges`, own repo
// and spaces) and the ones you joined (your `participations`; a challenge in
// someone else's repo is read publicly off their PDS, once per session).
//
//   const { items, loading } = useChallengeList()
//   items: [{ uri, challenge: { uri, value } | null, participation | null,
//             tracker | null, mine: bool, state: 'ready' | 'loading' | 'missing' }]
//
// Sorted: running ones first (ending soonest), then those still to start
// (starting soonest), then finished ones (most recent first). A row whose
// record is still being read is 'loading'; one that could not be read
// (offline, deleted, or in a space this account can't read) is 'missing'.
import { useEffect, useMemo, useState } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { dayOf, phaseOf } from '../utils/groups.js'

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/
const cache = new Map() // uri → { uri, value } | null (could not be read)
const inflight = new Map()

function read(uri) {
  if (cache.has(uri)) return Promise.resolve(cache.get(uri))
  if (inflight.has(uri)) return inflight.get(uri)
  const m = isSpaceUri(uri) ? null : PUBLIC_URI.exec(uri)
  if (!m) {
    cache.set(uri, null)
    return Promise.resolve(null)
  }
  const p = getRecordFromPds(m[1], m[2], m[3])
    .then((r) => {
      const rec = r?.value ? { uri: r.uri || uri, value: r.value } : null
      cache.set(uri, rec)
      return rec
    })
    // Offline or a host that didn't answer: tried again on the next visit.
    .catch(() => null)
    .finally(() => inflight.delete(uri))
  inflight.set(uri, p)
  return p
}

/** A record read earlier this session (or undefined), for a screen that opens one from the list. */
export function cachedChallenge(uri) {
  return cache.get(uri)
}

const PHASE_ORDER = { active: 0, upcoming: 1, ended: 2 }

export function sortChallengeItems(items, now = new Date()) {
  const key = (it) => {
    const v = it.challenge?.value
    if (!v) return [3, '']
    const phase = phaseOf(v, now)
    if (phase === 'active') return [0, dayOf(v.endDate) || '9999-12-31']
    if (phase === 'upcoming') return [1, dayOf(v.startDate) || '9999-12-31']
    // Finished: the most recent first.
    return [2, String(99999999 - Number((dayOf(v.endDate) || '0').replace(/-/g, '')))]
  }
  return [...items].sort((a, b) => {
    const [pa, ka] = key(a)
    const [pb, kb] = key(b)
    // Same day: the one you joined (or made) first, then by name.
    const ja = String(a.participation?.value?.createdAt || a.challenge?.value?.createdAt || '')
    const jb = String(b.participation?.value?.createdAt || b.challenge?.value?.createdAt || '')
    return pa - pb || ka.localeCompare(kb) || ja.localeCompare(jb) || String(a.challenge?.value?.name || a.uri).localeCompare(String(b.challenge?.value?.name || b.uri))
  })
}

export function useChallengeList(now = new Date()) {
  const { challenges, participations, trackers } = useTrackers()
  const own = useMemo(() => new Map((challenges || []).map((c) => [c.uri, c])), [challenges])
  const remoteUris = useMemo(
    () => [...new Set((participations || []).map((p) => p.value?.challenge).filter((u) => u && !own.has(u)))].sort(),
    [participations, own],
  )
  const key = remoteUris.join(' ')
  const [tick, setTick] = useState(0)
  const [pending, setPending] = useState(() => new Set(remoteUris.filter((u) => !cache.has(u))))

  useEffect(() => {
    const list = key ? key.split(' ') : []
    const todo = list.filter((u) => !cache.has(u))
    setPending(new Set(todo))
    if (!todo.length) return undefined
    let alive = true
    Promise.all(todo.map(read)).then(() => {
      if (!alive) return
      setPending(new Set())
      setTick((n) => n + 1)
    })
    return () => {
      alive = false
    }
  }, [key])

  const day = now.toDateString()
  const items = useMemo(() => {
    const byUri = new Map()
    const trackerOf = (p) => (p ? (trackers || []).find((t) => t.uri === p.value?.tracker) || null : null)
    for (const p of participations || []) {
      const uri = p.value?.challenge
      if (!uri || byUri.has(uri)) continue
      const local = own.get(uri)
      const remote = local ? null : cache.get(uri)
      const state = local || remote ? 'ready' : pending.has(uri) || !cache.has(uri) ? 'loading' : 'missing'
      byUri.set(uri, { uri, challenge: local || remote || null, participation: p, tracker: trackerOf(p), mine: !!local, state })
    }
    for (const c of challenges || []) {
      if (byUri.has(c.uri)) continue
      byUri.set(c.uri, { uri: c.uri, challenge: c, participation: null, tracker: null, mine: true, state: 'ready' })
    }
    return sortChallengeItems([...byUri.values()], new Date(day))
    // `tick` re-reads the cache once the remote reads land.
  }, [participations, challenges, trackers, own, pending, tick, day]) // eslint-disable-line react-hooks/exhaustive-deps

  return { items, loading: pending.size > 0 }
}

export default useChallengeList
