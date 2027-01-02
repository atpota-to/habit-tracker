// Community challenges (D-81) for the screens: what was read, and who may
// start one.
//
//   useCommunity({ maxAge })  the challenges, read again as the screen opens
//                             (ten minutes old at most, unless it asks for
//                             fresher) and when the connection is back
//   useCommunityHost()        null, or how this device may start one
//
// The account that hosts them reads its own from the store instead, so one it
// has just made, changed or deleted is so at once. Nobody is offered them who
// has blocked that account.
import { useCallback, useEffect, useMemo } from 'react'
import { COMMUNITY_OWNER_DID } from '../constants/community.js'
import { refreshCommunity, useCommunityStore } from '../state/communityStore.js'
import { useOnline } from '../state/syncStore.js'
import { isBlocked, useTrackers } from '../state/trackerStore.js'
import { communityOf } from '../utils/community.js'
import { useAuth } from './useAuth.js'
import { useOwnRecords } from './useOwnRecords.js'

const MINUTE = 60 * 1000
const NONE = []

/**
 * `{ status, challenges, refreshing, stale, retry, shut }`. `status`:
 * 'loading' until the first answer, then 'ready', else 'error' or 'offline'
 * (rule 9: an empty list means none only once it is 'ready'). `challenges`:
 * newest made first (utils/community.js#communityOf). `shut`: you blocked the
 * account that hosts them, so there are none for you.
 */
export function useCommunity({ maxAge = 10 * MINUTE } = {}) {
  const read = useCommunityStore()
  const online = useOnline()
  const { challenges } = useTrackers()
  const { session, isAuthenticated } = useAuth()
  const ownKnown = useOwnRecords() === 'known'
  const mine = isAuthenticated && session?.did === COMMUNITY_OWNER_DID && ownKnown
  const shut = !mine && isBlocked(COMMUNITY_OWNER_DID)
  useEffect(() => {
    if (!mine && !shut) refreshCommunity({ maxAge })
  }, [online, mine, shut, maxAge])
  const retry = useCallback(() => refreshCommunity(), [])
  const own = useMemo(() => (mine ? communityOf(challenges) : null), [mine, challenges])
  if (own) return { status: 'ready', challenges: own, refreshing: false, stale: false, retry, shut }
  if (shut) return { status: 'ready', challenges: NONE, refreshing: false, stale: false, retry, shut }
  return { status: read.status === 'idle' ? 'loading' : read.status, challenges: read.challenges, refreshing: read.refreshing, stale: read.stale, retry, shut }
}

/**
 * How this device may start one, or null when it can't: the account that
 * hosts them is signed in here. `self`: it is the account in use; from any
 * other, starting one switches to it first.
 */
export function useCommunityHost() {
  const { accounts, session, isAuthenticated } = useAuth()
  const me = isAuthenticated ? session?.did || null : null
  const self = me === COMMUNITY_OWNER_DID
  const beside = !self && !!me && (accounts || []).some((a) => a.did === COMMUNITY_OWNER_DID && a.signedIn)
  return useMemo(() => (self || beside ? { self } : null), [self, beside])
}
