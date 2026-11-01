import { useEffect, useState, useSyncExternalStore } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isSpaceUri, spaceOfUri } from '../utils/spaceUri.js'
import { useAuth } from './useAuth.js'
import { useSignedOut } from './useSignedOut.js'
import { groupChallengeByUri, loadGroupChallenges } from './useGroupsChallenges.js'
import { spaceLinkState } from '../state/spaceStore.js'

/*
 * Reading a challenge you don't hold in the store: one you joined in someone
 * else's repo, or one opened from a link. Shared by useChallengeRecord (a
 * challenge's page) and useChallengeList (Groups and challenges).
 *
 *   - A public challenge is read off its owner's PDS (getRecordFromPds). A
 *     not-found answer (400 or 404) means it is gone; anything else (offline,
 *     the PLC directory or the host not answering) means it is unreachable
 *     for now and is tried again next time.
 *   - A challenge in a group space is read across the group's members
 *     (useGroups#loadGroupChallenges, the BFF's /spaces/read): a member who
 *     isn't its owner holds nothing of it in their own repo. It is gone only
 *     after a whole read of the group that didn't hold it, or a refusal that
 *     says the group is gone for you (not a member, deleted, switched off);
 *     any other refusal is "can't reach it now".
 *   - Public challenges read are kept on this device per account, so a
 *     joined one still opens offline (it is a public record already).
 *   - Signed out (a visitor, P6.19) a public challenge reads as above; one
 *     in a space is never read (the read needs a session, so it could only
 *     fail as "the host didn't answer"): useChallengeRecord says `members`.
 */

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/
const STORE_PREFIX = 'tracker-challenges-read-'
const session = new Map() // uri → { uri, value } | null (gone), read this session
const unreachable = new Set() // uris whose last read failed without saying it was gone
const inflight = new Map()
const listeners = new Set()
let version = 0
const notify = () => {
  version++
  listeners.forEach((l) => l())
}

let storedFor = null
let stored = {} // uri → value, this account's public challenges read on an earlier visit
function loadStored(did) {
  if (storedFor === did) return
  storedFor = did
  stored = {}
  if (!did) return
  try {
    const raw = JSON.parse(localStorage.getItem(STORE_PREFIX + did) || '{}')
    if (raw && typeof raw === 'object') stored = raw
  } catch {
    stored = {}
  }
}
function writeStored() {
  if (!storedFor) return
  try {
    localStorage.setItem(STORE_PREFIX + storedFor, JSON.stringify(stored))
  } catch {}
}

/**
 * A challenge read earlier: `{ uri, value }`, null (gone) or undefined (not
 * read yet). `did` (the signed-in account) also looks in this device's copy.
 */
export function cachedChallenge(uri, did = storedFor) {
  if (session.has(uri)) return session.get(uri)
  if (isSpaceUri(uri)) return groupChallengeByUri(uri) || undefined
  loadStored(did)
  return stored[uri] ? { uri, value: stored[uri] } : undefined
}

/**
 * 'ready' | 'gone' | 'unreachable' | 'loading' | 'unread' for a uri not in
 * the store. A challenge in a group the person hasn't said to open yet
 * (loadGroupChallenges' 'confirm', while the group still waits for that) is
 * 'unread': nothing was read. One whose read gave up waiting for the spaces
 * store to know the account's groups is 'unreachable' (Try again).
 */
export function readState(uri) {
  if (inflight.has(uri)) return 'loading'
  if (session.has(uri)) return session.get(uri) ? 'ready' : 'gone'
  if (unreachable.has(uri)) return 'unreachable'
  return 'unread'
}

/**
 * Read one challenge (deduped; once per session unless `force`). Resolves
 * `{ uri, value }`, or null when it is gone or unreachable (see readState).
 */
export function readChallenge(uri, { oauthClient = null, did = null, force = false } = {}) {
  if (!uri) return Promise.resolve(null)
  if (!force && session.has(uri)) return Promise.resolve(session.get(uri))
  if (inflight.has(uri)) return inflight.get(uri)
  loadStored(did)
  let p
  if (isSpaceUri(uri)) {
    p = loadGroupChallenges(oauthClient, spaceOfUri(uri), { force }).then((out) => {
      const found = out?.challenges?.find((c) => c.uri === uri) || null
      if (found) {
        session.set(uri, { uri, value: found.value })
        unreachable.delete(uri)
        return session.get(uri)
      }
      // Only a whole, successful read of the group says it is gone, or a
      // refusal that the group is gone for you. A group that waits for the
      // person to say to open it (`confirm`, and its link still asks) read
      // nothing: the challenge stays 'unread', never 'unreachable', for
      // every surface that asks. A `confirm` that only means the wait for
      // the spaces store ran out (the link still 'wait', or 'open' by now)
      // asked the person nothing, and nothing would read it again: it
      // couldn't be read, so its page offers Try again.
      if ((out?.status === 'ready' && !out.partial) || out?.status === 'refused') {
        session.set(uri, null)
        unreachable.delete(uri)
      } else if (out?.status === 'confirm' && spaceLinkState(spaceOfUri(uri)) === 'confirm') unreachable.delete(uri)
      else unreachable.add(uri)
      return null
    })
  } else {
    const m = PUBLIC_URI.exec(uri)
    if (!m) {
      session.set(uri, null)
      notify()
      return Promise.resolve(null)
    }
    p = getRecordFromPds(m[1], m[2], m[3])
      .then((r) => {
        const rec = r?.value ? { uri: r.uri || uri, value: r.value } : null
        session.set(uri, rec)
        unreachable.delete(uri)
        if (rec) stored[uri] = rec.value
        else delete stored[uri]
        writeStored()
        return rec
      })
      .catch((err) => {
        // The PDS's not-found (RecordNotFound is a 400; some hosts say 404): it is gone.
        if (err?.status === 400 || err?.status === 404) {
          session.set(uri, null)
          unreachable.delete(uri)
          delete stored[uri]
          writeStored()
        } else unreachable.add(uri)
        return null
      })
  }
  p = p.finally(() => {
    inflight.delete(uri)
    notify()
  })
  inflight.set(uri, p)
  notify()
  return p
}

/** Re-render when any read lands. */
export function useChallengeReads() {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l)
      return () => listeners.delete(l)
    },
    () => version,
    () => version,
  )
}

/**
 * A challenge record by at-uri: yours from the store, else (a challenge you
 * joined, or one opened from a link) read as above. Salvaged from
 * `ChallengeDetailSheet` and `ChallengesView` (data-map §7.2).
 *
 * `initial` (a challenge value the caller already holds) shows at once while
 * the record is read; the record wins when it lands.
 *
 * Returns `{ challenge, local, loading, missing, unreachable, members, retry }`:
 * `challenge` is `{ uri, value }` or null, `local` whether it came from the
 * store, `missing` that it is gone (deleted, or not in a group you are in),
 * `unreachable` that it couldn't be read just now (offline, a host that
 * didn't answer), `members` that it is in a group's space and nobody is
 * signed in (only its members can read it, once signed in; nothing was
 * read), `retry()` reads again.
 */
export function useChallengeRecord(uri, { initial = null } = {}) {
  const { challenges } = useTrackers()
  const { oauthClient, session: auth } = useAuth()
  const did = auth?.did || null
  const members = useSignedOut() && !!uri && isSpaceUri(uri)
  useChallengeReads()
  const local = (uri && (challenges || []).find((c) => c.uri === uri)) || null
  const hasLocal = !!local
  const [tries, setTries] = useState(0)

  useEffect(() => {
    if (!uri || hasLocal || members) return
    readChallenge(uri, { oauthClient, did, force: tries > 0 })
  }, [uri, hasLocal, members, oauthClient, did, tries])

  const retry = () => setTries((n) => n + 1)
  if (members) return { challenge: null, local: false, loading: false, missing: false, unreachable: false, members: true, retry }
  const read = uri && !hasLocal ? cachedChallenge(uri, did) : undefined
  const state = uri && !hasLocal ? readState(uri) : 'ready'
  const challenge = local || read || (initial && uri && state !== 'gone' ? { uri, value: initial } : null)
  return {
    challenge,
    local: hasLocal,
    loading: !hasLocal && !read && (state === 'loading' || state === 'unread'),
    missing: !hasLocal && state === 'gone',
    unreachable: !hasLocal && !read && state === 'unreachable',
    members: false,
    retry,
  }
}
