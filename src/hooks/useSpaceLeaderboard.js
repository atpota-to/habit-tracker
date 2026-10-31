import { useCallback, useState, useEffect, useMemo, useRef } from 'react'
import { useAuth } from './useAuth.js'
import { loadSpaceFieldShared } from './useSpaceField.js'
import { challengeProgressFor, rankParticipants } from '../utils/challenge.js'
import { substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { fieldPlaces } from '../utils/spacesView.js'

const NONE = []
// How long the outbox must stay drained before a re-read, so a write that is
// still being queued (joining, logging) is up before the field is read again.
const SETTLE_MS = 700

/** A short signature of what this device holds of your place in a challenge. */
function placeSignature(mine, entries) {
  if (!mine) return 'out'
  let last = ''
  for (const e of entries) {
    const at = String(e?.value?.updatedAt || e?.value?.createdAt || '')
    if (at > last) last = at
  }
  return `${mine.uri} ${mine.value?.tracker || ''} ${entries.length} ${last}`
}

/**
 * The live standings for a challenge held in a group space.
 *
 * This is the one leaderboard in the app that works TODAY, because it doesn't
 * need the Jetstream consumer: permissioned repos never reach the firehose, so
 * there's nothing for an AppView to index and the field has to be assembled
 * from each member's repo. The backend does that (it holds the space
 * credential) and the scoring happens here, with the same pure function that
 * derives your own progress.
 *
 * Your own row comes from this device once the store has loaded (your
 * participation, the tracker it names and its entries), so joining, leaving
 * or logging shows on the board at once, offline too, without waiting for
 * the outbox. The field is read again once those writes are up, so the
 * others' rows are fresh as well.
 *
 * Each member is scored only from their own: a participant record counts
 * only with a tracker in the same writer's repo in this space (its URI's
 * author is the participant's DID), and only that writer's entries on it
 * (spaceService#loadSpaceChallengeField), as the public board's SQL has
 * `e.did = p.did`. A member can't take another's score or log onto their
 * tracker. One row per member (their latest participant record). The name
 * a participant record carries is self-declared, so it is never shown:
 * `displayName` is null and the board names each member from the group's
 * roster or their profile (useGroups#useGroupBoard).
 *
 * Returns { rows, loading, partial, error, refused, retry }. `partial` means
 * at least one member's host didn't answer (or a cap was hit): the board is
 * incomplete and must say so rather than present a short list as the final
 * word. `refused` is the refusal's code when the read was refused (the
 * group isn't open to you any more…), never an empty board. `retry()` reads
 * it again (a Try again).
 */
export function useSpaceLeaderboard(challenge) {
  const { oauthClient, session } = useAuth()
  const myDid = session?.did || null
  const store = useTrackers()
  const { online, pending, syncing } = useSync()
  const space = spaceOf(challenge)
  const substrate = challenge?.value?.substrate
  const uri = challenge?.uri

  const [state, setState] = useState({ field: null, loading: false, partial: false, error: null, refused: null })
  const [reads, setReads] = useState(0)

  // Your place in it on this device.
  const ready = store.status === 'ready'
  const mine = space && uri ? (store.participations || []).find((p) => p.value?.challenge === uri) || null : null
  const myTracker = mine ? (store.trackers || []).find((t) => t.uri === mine.value?.tracker) || null : null
  const myEntries = myTracker ? store.entriesByTracker?.[myTracker.uri] || NONE : NONE
  const signature = space && uri && ready ? placeSignature(mine, myEntries) : ''

  // What the last read was asked with; a change on this device asks again
  // once the outbox has drained (and stayed drained for a moment).
  const readWith = useRef(null)
  useEffect(() => {
    if (!space || !uri || !signature || readWith.current == null || readWith.current === signature) return undefined
    // Read before the store had loaded: nothing changed on this device since.
    if (readWith.current === '') {
      readWith.current = signature
      return undefined
    }
    if (!online || pending > 0 || syncing) return undefined
    const t = setTimeout(() => setReads((n) => n + 1), SETTLE_MS)
    return () => clearTimeout(t)
  }, [space, uri, signature, online, pending, syncing])

  useEffect(() => {
    if (!space || !uri || !oauthClient?.readSpace) {
      readWith.current = null
      setState({ field: null, loading: false, partial: false, error: null, refused: null })
      return undefined
    }
    let alive = true
    readWith.current = signature
    setState((s) => ({ ...s, loading: true, error: null, refused: null }))

    // Boards of the same (space, substrate) that mount together share one read.
    loadSpaceFieldShared(oauthClient, space, substrate)
      .then((field) => {
        if (alive) setState({ field, loading: false, partial: !!field.partial || !!field.truncated, error: null, refused: null })
      })
      .catch((e) => {
        const refused = e?.code === 'SpaceRefused' ? e.refused || null : null
        if (alive) setState((s) => ({ field: refused ? null : s.field, loading: false, partial: s.partial, error: e.message || 'error', refused }))
      })

    return () => {
      alive = false
    }
    // `signature` is recorded, not a trigger: `reads` asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [space, uri, substrate, oauthClient, reads])

  const rows = useMemo(() => {
    const field = state.field
    if (!space || !uri || !challenge?.value) return []
    const score = (tracker, entries) =>
      tracker ? challengeProgressFor(challenge.value, { ...tracker, substrate }, entries || [], { substrateOf, deriveGoalStatus }) : null
    // Once the store has loaded, it is the word on your own place: the field
    // may not have caught up with a join, a leave or a log on this device.
    const local = ready && !!myDid
    // Each member scored only from their own tracker and entries (space-board-1).
    const out = fieldPlaces(field, { space, challengeUri: uri, skip: local ? myDid : null }).map((p) => ({
      did: p.did,
      displayName: null,
      trackerUri: p.trackerUri,
      status: p.tracker ? score(p.tracker, p.entries) : null,
    }))
    if (local && mine && field) {
      out.push({
        did: myDid,
        displayName: null,
        trackerUri: mine.value?.tracker || null,
        status: score(myTracker, myEntries),
      })
    }
    return rankParticipants(out)
    // `signature` stands for mine, myTracker and myEntries.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [state.field, space, uri, challenge?.value, substrate, ready, myDid, signature])

  const retry = useCallback(() => setReads((n) => n + 1), [])
  return { rows, loading: state.loading, partial: state.partial, error: state.error, refused: state.refused, retry }
}
