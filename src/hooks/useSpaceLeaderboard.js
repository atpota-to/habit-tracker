import { useCallback, useState, useEffect, useMemo, useRef } from 'react'
import { useAuth } from './useAuth.js'
import { useMinute } from './useMinute.js'
import { loadSpaceFieldShared } from './useSpaceField.js'
import { loadMemberTrackers } from '../services/memberTrackers.js'
import { challengeProgressFor, rankParticipants, trackersOutside, withOutside } from '../utils/challenge.js'
import { linesMeasure, memberDays } from '../utils/challengeLines.js'
import { dayKey } from '../utils/dates.js'
import { substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'

const NONE = []
// How long the outbox must stay drained before a re-read, so a write that is
// still being queued (joining, logging) is up before the field is read again.
const SETTLE_MS = 700

const dayOf = (iso) => String(iso || '').slice(0, 10) || null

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
 * Someone may count it with a tracker outside the group (D-57: a public one,
 * their Books): what the group's repos don't hold is read where it is public
 * (services/memberTrackers.js), and the board waits for both.
 *
 * Returns { rows, loading, partial, error, retry }. `partial` means at least
 * one member's host (or a tracker they count it with) didn't answer — the board is incomplete and must say so
 * rather than present a short list as the final word. `retry()` reads it
 * again (a Try again).
 */
export function useSpaceLeaderboard(challenge) {
  const { oauthClient, session } = useAuth()
  const myDid = session?.did || null
  const store = useTrackers()
  const { online, pending, syncing } = useSync()
  const today = dayKey(useMinute())
  const space = spaceOf(challenge)
  const substrate = challenge?.value?.substrate
  const uri = challenge?.uri

  const [state, setState] = useState({ field: null, loading: false, partial: false, error: null })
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
      setState({ field: null, loading: false, partial: false, error: null })
      return undefined
    }
    let alive = true
    readWith.current = signature
    setState((s) => ({ ...s, loading: true, error: null }))

    // Boards of the same (space, substrate) that mount together share one read.
    loadSpaceFieldShared(oauthClient, space, substrate)
      .then(async (shared) => {
        const list = alive ? trackersOutside(shared, challenge, ready ? myDid : null) : []
        const v = challenge.value || {}
        const field = list.length ? withOutside(shared, await loadMemberTrackers(list, { start: dayOf(v.startDate), end: dayOf(v.endDate) })) : shared
        if (alive) setState({ field, loading: false, partial: field.partial, error: null })
      })
      .catch((e) => {
        if (alive) setState((s) => ({ field: s.field, loading: false, partial: s.partial, error: e.message }))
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
    // Each member's days, for the challenge's lines (D-51); null where they can't be read.
    const measure = linesMeasure(challenge.value, { space: true })
    const daysOf = (tracker, entries) => (tracker && measure ? memberDays(challenge.value, { ...tracker, substrate }, entries || [], measure) : null)
    const byUri = new Map((field?.trackers || []).map((t) => [t.uri, t]))
    // Once the store has loaded, it is the word on your own place: the field
    // may not have caught up with a join, a leave or a log on this device.
    const local = ready && !!myDid
    const out = (field?.participants || [])
      .filter((p) => p.value?.challenge === uri && !(local && p.did === myDid))
      .map((p) => {
        const tracker = byUri.get(p.value?.tracker)
        return {
          did: p.did,
          displayName: p.value?.displayName || null,
          trackerUri: p.value?.tracker || null,
          status: tracker ? score(tracker, field.entriesByTracker[tracker.uri]) : null,
          days: tracker ? daysOf(tracker, field.entriesByTracker[tracker.uri]) : null,
        }
      })
    if (local && mine && field) {
      out.push({
        did: myDid,
        displayName: mine.value?.displayName || null,
        trackerUri: mine.value?.tracker || null,
        status: score(myTracker, myEntries),
        days: daysOf(myTracker, myEntries),
      })
    }
    return rankParticipants(out)
    // `today`: a streak, and a limit's or a total's own period, are read as of now.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [state.field, space, uri, challenge?.value, substrate, ready, myDid, mine, myTracker, myEntries, today])

  const retry = useCallback(() => setReads((n) => n + 1), [])
  return { rows, loading: state.loading, partial: state.partial, error: state.error, retry }
}
