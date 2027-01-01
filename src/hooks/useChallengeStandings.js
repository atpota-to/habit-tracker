// useChallengeStandings(challenge): a public challenge's cross-user standings
// from the AppView (AV), for D13. The consumer indexes every participant
// record and entry, and `trackerapp_challenge_leaderboard` (sql/020) sums
// each participant's entries inside the window and counts the days logged.
// The read is services/challengeService.js#loadChallengeStandings, which
// owns the dark state, and which a challenge's page begins with its record
// (`beginChallengeReads`); names come from Bluesky.
//
//   const { rows, of, place, configured, loading, measure, answered, failed, retry } = useChallengeStandings(challenge, { enabled, blocks, myDid })
//   rows: [{ did, handle, name, current }]   current is a real number (km, days, entries);
//         a record number, so a measured challenge's is in its base unit
//         (metres), converted only where it prints (utils/groups.js#fmtFor)
//   of: how many the board ranks, which a long one reads only the top of;
//   place: where `myDid` stands on it past those (null otherwise, and when
//         that couldn't be read): utils/groups.js#rankPage puts both to use
//   answered: the AppView answered this read (an empty board is then true
//             only once hooks/useFriendsAppView is live: rows make it so)
//   failed: it is set up but the read didn't come back (offline, or the
//           AppView not answering); `retry()` reads it again, and so does
//           the device coming back online
//   blocks: who to leave out (hooks/useChallengeBlocks): until it is known
//           the board is loading, and has failed when that read has
//
// It reads only where the view measures what this app scores you by
// (utils/groups.js#boardMeasure): a reach that adds up (number, list) as the
// window's total, a streak as the days logged. A mean, a limit, a range,
// time, datasets and projects would set your figure beside a different one
// for everyone else, so they read nothing and the screen shows your own
// figure with an honest note. `blocked` (a Set of DIDs) drops their rows.
//
// Until the consumer is deployed every table is empty, so `rows` is []. A
// challenge in a space never reaches the AppView (it is off the firehose):
// pass `enabled: false` and use hooks/useSpaceLeaderboard instead. Never throws.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { challengeReadsConfigured, loadChallengeStandings, standingsKey } from '../services/challengeService.js'
import { getProfiles } from '../services/bskyService.js'
import { fromStored } from '../utils/scale.js'
import { recordScale } from '../utils/figures.js'
import { pickUp } from '../utils/headStart.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { boardMeasure, rankOrder } from '../utils/groups.js'
import { useOnline } from '../state/syncStore.js'
import { markAppViewLive } from './useFriendsAppView.js'

const NONE = { rows: [], of: 0, place: null }

/** One leaderboard row → a real-valued figure, by the board's measure. */
export function standingValue(row, v) {
  if (!row) return null
  const measure = boardMeasure(v)
  if (measure === 'days') return Number(row.days_logged) || 0
  const total = Number(row.total) || 0
  // A record number (the base unit when the template measures, D-24): the figures convert where they print.
  if (v?.substrate === 'number') return fromStored(total, recordScale(v?.template || {}))
  return total
}

export function useChallengeStandings(challenge, { enabled = true, blocks = null, myDid = null } = {}) {
  const uri = challenge?.uri || null
  const v = challenge?.value || null
  const measure = boardMeasure(v)
  const on = !!(enabled && uri && challengeReadsConfigured() && !isSpaceUri(uri) && measure)
  const [state, setState] = useState({ ...NONE, loading: on, answered: false, failed: false })
  const [nonce, setNonce] = useState(0)
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // Back online after a read that failed: read it again.
  const online = useOnline()
  useEffect(() => {
    if (online !== false && state.failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  useEffect(() => {
    if (!on) {
      setState({ ...NONE, loading: false, answered: false, failed: false })
      return undefined
    }
    let alive = true
    setState((s) => ({ ...s, loading: true }))
    ;(async () => {
      const how = { viewerDid: myDid, least: rankOrder(v) === 'asc' }
      const read = () => loadChallengeStandings(uri, how)
      const res = await (nonce ? read() : pickUp(standingsKey(uri, how), read))
      if (!alive) return
      if (!res.answered || !res.rows.length) {
        setState({ ...NONE, loading: false, answered: res.answered, failed: res.failed })
        return
      }
      markAppViewLive()
      try {
        const profiles = await getProfiles(res.rows.map((r) => r.participant_did))
        if (!alive) return
        const rows = res.rows.map((r) => {
          const p = profiles.get(r.participant_did) || {}
          const handle = p.handle || r.participant_handle || ''
          return { did: r.participant_did, handle, name: p.displayName || handle || 'Someone', current: standingValue(r, v) }
        })
        setState({ rows, of: res.of, place: res.place, loading: false, answered: true, failed: false })
      } catch {
        if (alive) setState({ ...NONE, loading: false, answered: false, failed: true })
      }
    })()
    return () => {
      alive = false
    }
    // The figures depend on the substrate, goal and scale, which never change after create.
  }, [on, uri, nonce, myDid]) // eslint-disable-line react-hooks/exhaustive-deps

  const blocked = blocks?.blocked
  const rows = useMemo(() => (blocked && blocked.size ? state.rows.filter((r) => !blocked.has(r.did)) : state.rows), [state.rows, blocked])
  const askAgain = blocks?.retry
  const retryAll = useCallback(() => {
    askAgain?.()
    retry()
  }, [askAgain, retry])
  // Nobody is on a board until it is known who blocked you (hooks/useChallengeBlocks).
  if (on && blocks && !blocks.known) {
    return { ...NONE, loading: state.loading || blocks.busy || !blocks.failed, configured: true, measure, answered: false, failed: blocks.failed || state.failed, retry: retryAll }
  }
  // The people left out stand among the ones read, so before anyone past them.
  const hidden = state.rows.length - rows.length
  return { rows, of: state.of - hidden, place: state.place == null ? null : state.place - hidden, loading: state.loading, configured: challengeReadsConfigured(), measure: on ? measure : null, answered: on && state.answered, failed: on && state.failed, retry }
}

export default useChallengeStandings
