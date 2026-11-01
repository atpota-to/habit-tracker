// useChallengeList(): every challenge you are in or made, for Groups and
// challenges (D12): the ones you created (the store's `challenges`, own repo
// and spaces) and the ones you joined (your `participations`; a challenge in
// someone else's repo is read with useChallengeRecord#readChallenge: off its
// owner's PDS, or across a group's members for one in a space; once per
// session, and a public one read before shows at once from this device).
//
//   const { items, loading } = useChallengeList()
//   items: [{ uri, challenge: { uri, value } | null, participation | null,
//             tracker | null, mine: bool,
//             state: 'ready' | 'loading' | 'confirm' | 'missing' | 'unreachable' }]
//
// Sorted: running ones first (ending soonest), then those still to start
// (starting soonest), then finished ones (most recent first). A row whose
// record is still being read is 'loading'; one in a group that isn't one of
// yours and that you haven't said to open (spaceStore#spaceLinkState
// 'confirm') read nothing and is 'confirm': its page asks Open it, and the
// list reads it once the link opens; one that is gone (deleted, or in a
// group this account is no longer in) is 'missing'; one that couldn't be
// read just now (offline, a host that didn't answer) is 'unreachable'.
import { useEffect, useMemo } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { spaceLinkState, useSpaces } from '../state/spaceStore.js'
import { dayOf, phaseOf } from '../utils/groups.js'
import { isSpaceUri, spaceOfUri } from '../utils/spaceUri.js'
import { useAuth } from './useAuth.js'
import { cachedChallenge, readChallenge, readState, useChallengeReads } from './useChallengeRecord.js'
import { useGroupCacheVersion } from './useGroupsChallenges.js'

export { cachedChallenge }

const PHASE_ORDER = { active: 0, upcoming: 1, ended: 2 }

export function sortChallengeItems(items, now = new Date()) {
  const key = (it) => {
    const v = it.challenge?.value
    if (!v) return [3, '']
    const phase = phaseOf(v, now)
    if (phase === 'active') return [PHASE_ORDER.active, dayOf(v.endDate) || '9999-12-31']
    if (phase === 'upcoming') return [PHASE_ORDER.upcoming, dayOf(v.startDate) || '9999-12-31']
    // Finished: the most recent first.
    return [PHASE_ORDER.ended, String(99999999 - Number((dayOf(v.endDate) || '0').replace(/-/g, '')))]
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
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  const reads = useChallengeReads()
  const groupReads = useGroupCacheVersion()
  const own = useMemo(() => new Map((challenges || []).map((c) => [c.uri, c])), [challenges])
  const remoteUris = useMemo(
    () => [...new Set((participations || []).map((p) => p.value?.challenge).filter((u) => u && !own.has(u)))].sort(),
    [participations, own],
  )
  const key = remoteUris.join(' ')
  // Whether each one's group may be read now: a link that only waited for
  // Open (or for this device to know your groups) and is open now is read.
  const sp = useSpaces()
  const linkOf = (uri) => (isSpaceUri(uri) ? spaceLinkState(spaceOfUri(uri), sp) : 'open')
  const openKey = remoteUris.filter((u) => linkOf(u) === 'open').join(' ')

  useEffect(() => {
    for (const uri of key ? key.split(' ') : []) readChallenge(uri, { oauthClient, did })
  }, [key, oauthClient, did])
  useEffect(() => {
    for (const uri of openKey ? openKey.split(' ') : []) if (readState(uri) === 'unread') readChallenge(uri, { oauthClient, did })
    // Only a link that opened reads again; `key` changing reads above.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [openKey])

  const day = now.toDateString()
  const items = useMemo(() => {
    const byUri = new Map()
    const trackerOf = (p) => (p ? (trackers || []).find((t) => t.uri === p.value?.tracker) || null : null)
    for (const p of participations || []) {
      const uri = p.value?.challenge
      if (!uri || byUri.has(uri)) continue
      const local = own.get(uri)
      const rs = local ? 'ready' : readState(uri)
      // A record read before shows while it is read again, unless the read says it is gone.
      const remote = local || rs === 'gone' ? null : cachedChallenge(uri, did) || null
      // Nothing read and nothing reading, because the group waits for Open: never 'loading'.
      const waitsForOpen = rs === 'unread' && linkOf(uri) === 'confirm'
      const state = local || remote ? 'ready' : rs === 'gone' ? 'missing' : rs === 'unreachable' ? 'unreachable' : waitsForOpen ? 'confirm' : 'loading'
      byUri.set(uri, { uri, challenge: local || remote || null, participation: p, tracker: trackerOf(p), mine: !!local, state })
    }
    for (const c of challenges || []) {
      if (byUri.has(c.uri)) continue
      byUri.set(c.uri, { uri: c.uri, challenge: c, participation: null, tracker: null, mine: true, state: 'ready' })
    }
    return sortChallengeItems([...byUri.values()], new Date(day))
    // `reads` and `groupReads` re-read the caches once the remote reads land;
    // `sp`, whether a group waits for Open.
  }, [participations, challenges, trackers, own, day, did, reads, groupReads, sp])

  return { items, loading: items.some((it) => it.state === 'loading') }
}

export default useChallengeList
