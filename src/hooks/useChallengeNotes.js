// useChallengeNotes(challenge): the notes people leave on a challenge
// (data-map §6.11: "Notes on a challenge"). A note is a `…comment` record
// with the challenge as its subject (`postComment`, written through the
// offline-first outbox):
//
//   - a public challenge: everyone's notes from the AppView (`loadEngagement`,
//     dark until the consumer deploys, so empty) and your own read off your
//     repo (so they show today, on any device);
//   - a group's challenge: the note follows the challenge into its space (the
//     group type declares comments) and every member's notes are read across
//     the group (the BFF's /spaces/read), which works today;
//   - a note you just posted shows at once and is kept on this device until a
//     read returns it (the outbox may not have sent it yet).
//
// Accounts you blocked, or who blocked you, are left out (`blockedDids`).
//
// Signed out (a visitor, P6.19) a public challenge's notes are read from the
// AppView as anyone's are; a group's are never read (a space read needs a
// session), and `post` refuses.
//
// A read that didn't come back (the AppView, your repo or the group's
// members not answering, or offline) sets `failed`, which is not the same as
// nobody having left a note: what did come back still shows, `retry()` reads
// again (`retrying` while it does), and it reads again by itself when the
// device comes back online.
//
// A group's read the backend refused (the group isn't open to you any more,
// it was deleted…) is a failure too, never "no notes": `refused` carries its
// code (constants/spaces.js#REFUSAL_CODES).
//
//   const { notes, loading, failed, refused, retry, retrying, busy, post } = useChallengeNotes(challenge)
//   notes: [{ id, uri, did, text, createdAt, mine }], oldest first
//   post(text) → Promise<boolean>
import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { postComment, spaceOf, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { useSync } from '../state/syncStore.js'
import { ownBlockRead } from './useOwnRecords.js'
import { loadEngagement } from '../services/feedService.js'
import { readAcrossMembers } from '../services/spaceService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { splitAtUri } from '../utils/permalinks.js'
import { mergeNotes, NOTE_MAX } from '../utils/groupsNotes.js'

export { NOTE_MAX }

const KEY = 'tracker-challenge-notes-'
const KEEP = 30 // your own unsent or unread notes kept per challenge
const PAGES = 3 // pages of your own comments read (100 each, newest first)

/* ---- your notes posted on this device, per account, until a read returns them ---- */

function readKept(did) {
  if (!did) return {}
  try {
    const raw = JSON.parse(localStorage.getItem(KEY + did) || '{}')
    return raw && typeof raw === 'object' ? raw : {}
  } catch {
    return {}
  }
}
function writeKept(did, all) {
  if (!did) return
  try {
    localStorage.setItem(KEY + did, JSON.stringify(all))
  } catch {}
}
function keptFor(did, uri) {
  const list = readKept(did)[uri]
  return Array.isArray(list) ? list : []
}
function setKept(did, uri, list) {
  const all = readKept(did)
  if (list.length) all[uri] = list.slice(-KEEP)
  else delete all[uri]
  writeKept(did, all)
}

/* ---- reads ---- */

async function readOwn(agent, did, subject) {
  const out = []
  let cursor
  for (let page = 0; page < PAGES; page++) {
    const res = await agent.com.atproto.repo.listRecords({ repo: did, collection: TRACKER_COLLECTIONS.comment, limit: 100, cursor })
    for (const r of res?.data?.records || []) {
      if (r?.value?.subject === subject) out.push({ uri: r.uri, did, text: r.value.text, createdAt: r.value.createdAt })
    }
    cursor = res?.data?.cursor
    if (!cursor) break
  }
  return out
}

async function readGroup(oauthClient, space, subject) {
  const out = await readAcrossMembers(oauthClient, space, [TRACKER_COLLECTIONS.comment])
  return {
    notes: (out?.records || [])
      .filter((r) => r?.collection === TRACKER_COLLECTIONS.comment && r.value?.subject === subject)
      .map((r) => ({ uri: r.uri, did: r.did || splitAtUri(r.uri)?.did || null, text: r.value.text, createdAt: r.value.createdAt })),
    partial: !!out?.partial || !!out?.truncated,
  }
}

export function useChallengeNotes(challenge) {
  const { oauthClient, session } = useAuth()
  const myDid = session?.did || null
  const uri = challenge?.uri || null
  const space = challenge ? spaceOf(challenge) : null
  const [read, setRead] = useState({ uri: null, notes: [], loading: false, partial: false, failed: false, refused: null })
  const [kept, setKeptState] = useState(() => (uri ? keptFor(myDid, uri) : []))
  const [busy, setBusy] = useState(false)
  const [nonce, setNonce] = useState(0)

  useEffect(() => {
    setKeptState(uri ? keptFor(myDid, uri) : [])
  }, [uri, myDid])

  useEffect(() => {
    if (!uri) return undefined
    let alive = true
    // Try again keeps the notes it showed until the read lands.
    setRead((prev) => (nonce && prev.uri === uri ? { ...prev, loading: true } : { uri, notes: [], loading: true, partial: false, failed: false, refused: null }))
    const { blockedDids, localOutgoing } = ownBlockRead()
    const blocked = new Set(blockedDids)
    let failed = false
    const heard = () => {
      failed = true
    }
    const load = space
      ? myDid && oauthClient?.readSpace
        ? readGroup(oauthClient, space, uri)
        : Promise.resolve({ notes: [], partial: false })
      : Promise.all([
          loadEngagement(uri, myDid, blockedDids, { localOutgoing, onError: heard }).then((e) => e.comments || []),
          myDid && oauthClient?.agent
            ? readOwn(oauthClient.agent, myDid, uri).catch(() => {
                heard()
                return []
              })
            : Promise.resolve([]),
        ]).then(([theirs, own]) => ({ notes: [...theirs, ...own], partial: false }))
    load
      .then(({ notes, partial }) => {
        if (!alive) return
        const shown = notes.filter((n) => n.did === myDid || !blocked.has(n.did))
        setRead({ uri, notes: shown, loading: false, partial, failed, refused: null })
        // A note this device kept that the read now returns needs keeping no longer.
        const have = new Set(shown.map((n) => n.uri).filter(Boolean))
        const left = keptFor(myDid, uri).filter((n) => !n.uri || !have.has(n.uri))
        setKept(myDid, uri, left)
        setKeptState(left)
      })
      .catch((e) => {
        const refused = e?.code === 'SpaceRefused' ? e.refused || null : null
        if (alive) setRead((prev) => ({ uri, notes: prev.uri === uri ? prev.notes : [], loading: false, partial: false, failed: true, refused }))
      })
    return () => {
      alive = false
    }
  }, [uri, space, myDid, oauthClient, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // Back online after a read that failed: read it again.
  const { online } = useSync()
  const failedRead = read.uri === uri && !read.loading && read.failed
  useEffect(() => {
    if (online !== false && failedRead) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  const post = useCallback(
    async (raw) => {
      const text = String(raw || '').trim()
      if (!text || busy || !uri || !myDid) return false
      setBusy(true)
      try {
        const res = await postComment({
          subjectUri: uri,
          subjectDid: splitAtUri(uri)?.did || undefined,
          subjectCollection: TRACKER_COLLECTIONS.challenge,
          text: Array.from(text).slice(0, NOTE_MAX).join(''),
        })
        if (!res) return false
        const row = { uri: res.uri || null, did: myDid, text: res.value?.text || text, createdAt: res.value?.createdAt || new Date().toISOString() }
        const next = [...keptFor(myDid, uri), row]
        setKept(myDid, uri, next)
        setKeptState(next)
        return true
      } catch {
        pushToast('Couldn’t post the note. Try again.', 'error')
        return false
      } finally {
        setBusy(false)
      }
    },
    [busy, uri, myDid],
  )

  // Someone you block from a note's More menu goes at once, before any read again.
  const { blocks } = useTrackers()
  const notes = useMemo(() => {
    const blocked = new Set((blocks || []).map((b) => b.value?.subject).filter(Boolean))
    const fromRead = read.uri === uri ? read.notes.filter((n) => n.did === myDid || !blocked.has(n.did)) : []
    return mergeNotes(fromRead, kept, myDid)
  }, [read, uri, kept, myDid, blocks])
  const mineRead = read.uri === uri
  return {
    notes,
    loading: !mineRead || (read.loading && !read.failed),
    partial: read.partial,
    failed: mineRead && read.failed,
    refused: mineRead ? read.refused : null,
    retry,
    retrying: mineRead && read.failed && read.loading,
    busy,
    post,
  }
}

export default useChallengeNotes
