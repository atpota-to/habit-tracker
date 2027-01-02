// useChallengeStandings(challenge): a public challenge's cross-user standings
// from the AppView (AV), for D13. The consumer indexes every participant
// record and entry, and `trackerapp_challenge_leaderboard` (sql/039) works out
// each participant's figure inside the window.
// The read is services/challengeService.js#loadChallengeStandings, which
// owns the dark state, and which a challenge's page begins with its record
// (`beginChallengeReads`); names come from Bluesky.
//
//   const { rows, of, place, configured, loading, measure, answered, failed, retry } = useChallengeStandings(challenge, { enabled, blocks, myDid })
//   rows: [{ did, handle, name, avatar, current }]   current is a real number (km, weeks, entries);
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
// (utils/groups.js#boardMeasure): a reach that adds up as the window's total,
// an average as one, a project's steps done, the longest run or how many weeks
// count. A latest reading, a limit, a range and a form's worked-out total would set
// your figure beside a different one for everyone else, so they read nothing
// and the screen shows your own figure with an honest note. So does a form, a
// project, an average or one won on days where the index has no view that
// measures it yet (`newerBoard`, `boardSays`). `blocked` (a Set of DIDs) drops their rows.
//
// Until the consumer is deployed every table is empty, so `rows` is []. A
// challenge in a space never reaches the AppView (it is off the firehose):
// pass `enabled: false` and use hooks/useSpaceLeaderboard instead. Never throws.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { challengeReadsConfigured, loadChallengeStandings, standingsKey } from '../services/challengeService.js'
import { getProfiles } from '../services/bskyService.js'
import { pickUp } from '../utils/headStart.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { boardFigure, boardMeasure, boardSays, newerBoard, rankOrder } from '../utils/groups.js'
import { useOnline } from '../state/syncStore.js'
import { markAppViewLive } from './useFriendsAppView.js'

const NONE = { rows: [], of: 0, place: null }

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
      const how = { viewerDid: myDid, least: rankOrder(v) === 'asc', newer: newerBoard(v) }
      const read = () => loadChallengeStandings(uri, how)
      let res = await (nonce ? read() : pickUp(standingsKey(uri, how), read))
      // The one begun early asks what the rows measure, which a view from before sql/036 can't say and an ordinary board doesn't need.
      if (!res.answered && !res.failed && !how.newer) res = await read()
      if (!alive) return
      const online = res.answered && boardSays(res.rows, v)
      if (!online || !res.rows.length) {
        setState({ ...NONE, loading: false, answered: online, failed: res.failed })
        return
      }
      markAppViewLive()
      try {
        const profiles = await getProfiles(res.rows.map((r) => r.participant_did))
        if (!alive) return
        const rows = res.rows.map((r) => {
          const p = profiles.get(r.participant_did) || {}
          const handle = p.handle || r.participant_handle || ''
          return { did: r.participant_did, handle, name: p.displayName || handle || 'Someone', avatar: p.avatar || '', current: boardFigure(r, v) }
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
