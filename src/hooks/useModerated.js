// useModerated({ viewerDid, did, uris }): has a moderator taken this down?
// (D-61; docs/MODERATION.md §4.) For a page read straight from someone's
// host (a tracker, a challenge, a profile's head), which the index's own
// rules can't reach.
//
//   { known, stopped, hidden, failed, busy, retry }
//
// `stopped`: nothing of `did` is shown to anyone else. `hidden`: one of
// `uris` is hidden for everyone (a check-in of a hidden tracker is). `known`
// is false until the index answered and stays false after a failure, with
// `failed`, so a page holds what it read until it can say (a failed read is
// never read as "nothing is hidden"). Your own things are never asked about:
// the person isn't told.
//
// The index is asked by an account's DID and a record's at://<did>/… address
// and no other way, so a caller must have resolved a handle first
// (app/RecordRoute.jsx#ShortRecordRoute does, for the two short addresses).
// Given a handle, or an address that begins with one, this says nothing is
// known and never will: it holds the page rather than ask a question whose
// answer is always "not hidden". A record in a space isn't in the index and
// is left out.
//
// An account that is only kept off feeds reads as nothing here: its pages
// still open.
//
// Answers are kept ten minutes, so a page opened again doesn't ask again,
// and a hide reaches a page that is already open at its next visit. A
// moderator's own actions are laid over it at once (state/moderationStore):
// what stands in their list is down without asking, and an answer from
// before they last acted on that account is asked for again, since what they
// did may reach further than the one record (a tracker's check-ins).
//
// useTakenDown(viewerDid, uris) is the same question for a LIST of other
// people's records read from their hosts (the challenges you joined).
import { useCallback, useEffect, useMemo, useState } from 'react'
import { loadModerated } from '../services/moderationService.js'
import { useModerationState } from '../state/moderationStore.js'
import { useOnline } from '../state/syncStore.js'
import { probeKeys, probeOwner as ownerOf } from '../utils/moderator.js'

const KEEP_MS = 10 * 60 * 1000
const MOST = 200 // what the probe reads of each list (sql/038)
const answers = new Map() // 'did:…' or 'at://did:…' → { hit, at }, `at` when it was asked

/** For the checks and a sign-out: forget every answer. */
export function forgetModerated() {
  answers.clear()
}

const NOTHING = Object.freeze({ known: true, stopped: false, hidden: false, failed: false, busy: false, retry: () => {} })
const HELD = Object.freeze({ known: false, stopped: false, hidden: false, failed: false, busy: true, retry: () => {} })

/**
 * The answers for `wanted` (keys joined by a newline): asked once, kept, and
 * asked again after a failure or once a moderator acted on their owner.
 * → { answered, failed, busy, retry, said(key) }
 */
function useAnswers(wanted) {
  const online = useOnline()
  const mod = useModerationState()
  const keys = useMemo(() => (wanted ? wanted.split('\n') : []), [wanted])
  const [state, setState] = useState({ wanted: '', failed: false, at: 0 })
  const [nonce, setNonce] = useState(0)
  const [reading, setReading] = useState('')

  const touched = mod.touched
  // What stands in this moderator's own list is down without asking.
  const standing = (key) => (key.startsWith('did:') ? mod.index.accounts.get(key)?.action === 'stop' : mod.index.hidden.has(key))
  const fresh = (key, now) => {
    const a = answers.get(key)
    return !!a && now - a.at < KEEP_MS && a.at >= (touched.get(ownerOf(key)) || 0)
  }
  const now = Date.now()
  const missing = keys.filter((k) => !standing(k) && !fresh(k, now))
  const answered = missing.length === 0
  // When this moderator last acted on any of them: a change asks again.
  const stamp = keys.reduce((max, k) => Math.max(max, touched.get(ownerOf(k)) || 0), 0)

  useEffect(() => {
    if (!wanted || answered) return undefined
    let alive = true
    setReading(wanted)
    // Stamped with when it was ASKED: an answer on its way while a moderator
    // acts is older than the action, and asked for again.
    const at = Date.now()
    const ask = wanted.split('\n').filter((k) => !fresh(k, at))
    const parts = []
    for (let i = 0; i < ask.length; i += MOST) parts.push(ask.slice(i, i + MOST))
    Promise.all(parts.map((part) => loadModerated({ dids: part.filter((k) => k.startsWith('did:')), uris: part.filter((k) => k.startsWith('at://')) })))
      .then((got) => {
        for (const k of ask) answers.set(k, { hit: got.some((g) => g.dids.has(k) || g.uris.has(k)), at })
        if (alive) setState({ wanted, failed: false, at })
      })
      .catch(() => {
        if (alive) setState({ wanted, failed: true, at })
      })
      .finally(() => {
        if (alive) setReading('')
      })
    return () => {
      alive = false
    }
    // `online` and `nonce` read it again after a failure, `stamp` after a
    // moderator's own action; `fresh` reads the store as this render saw it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [wanted, answered, online, nonce, stamp])

  const retry = useCallback(() => setNonce((n) => n + 1), [])
  return {
    answered,
    failed: !answered && state.wanted === wanted && state.failed,
    busy: !answered && reading === wanted,
    retry,
    said: (key) => standing(key) || (fresh(key, now) && !!answers.get(key)?.hit),
  }
}

export function useModerated({ viewerDid = null, did = null, uris = [] } = {}) {
  // Never about the viewer's own; a handle can't be asked, so nothing is known.
  const { keys, held } = probeKeys({ viewerDid, did, uris })
  const wanted = keys.join('\n')
  const a = useAnswers(wanted)
  if (held) return HELD
  if (!wanted) return NOTHING
  const known = a.answered
  return {
    known,
    stopped: known && !!did && a.said(did),
    hidden: known && wanted.split('\n').some((k) => k.startsWith('at://') && a.said(k)),
    failed: a.failed,
    busy: a.busy,
    retry: a.retry,
  }
}

export default useModerated

const NONE = Object.freeze(new Set())

/**
 * Which of `uris` a moderator took down: hidden, or of an account that isn't
 * shown. For a list of other people's records read from their hosts (the
 * challenges you joined, on Home, Friends and Groups). → a Set of those
 * addresses, the same Set while it says the same.
 *
 * One it can't say about (not asked yet, or the index didn't answer) is NOT
 * in it, so the list keeps it: the list is your own, you have seen what is
 * in it, and the record's own page still asks before it draws. That is the
 * one place a failed answer doesn't hold what it is about.
 */
export function useTakenDown(viewerDid, uris) {
  const records = [...new Set((uris || []).filter((u) => typeof u === 'string' && u.startsWith('at://did:') && (!viewerDid || ownerOf(u) !== viewerDid)))].sort()
  const wanted = [...new Set([...records.map(ownerOf), ...records])].join('\n')
  const a = useAnswers(wanted)
  const down = records.filter((u) => a.said(u) || a.said(ownerOf(u))).join('\n')
  return useMemo(() => (down ? new Set(down.split('\n')) : NONE), [down])
}

/**
 * A block read and a moderation read as one gate, in `useBlockedBy`'s shape
 * (hooks/useChallengeBlocks.js), so a page that already waits for the one
 * waits for both: `known` once both answered, `failed` when either didn't,
 * `retry` reading again whichever is out, and `down`: a moderator took it
 * down (the account, or one of the records asked about).
 */
export function withTaken(by, taken) {
  const known = !!by.known && !!taken.known
  return {
    ...by,
    known,
    failed: !known && (!!by.failed || !!taken.failed),
    busy: !known && (!!by.busy || !!taken.busy),
    retry: () => {
      if (!by.known) by.retry?.()
      if (!taken.known) taken.retry?.()
    },
    down: known && (taken.stopped || taken.hidden),
    stopped: known && taken.stopped,
  }
}
