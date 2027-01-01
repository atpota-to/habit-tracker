// useChallengeBoard(challenge, { myDid, joined, tracker }): the board a
// challenge draws (D13) and its Groups row reads (D12 "3rd of 6"), one rule
// for both:
//
//   - a group's challenge: its members' board, assembled from their repos
//     (useGroups#useGroupBoard; works today);
//   - a public challenge: the AppView's board (useChallengeStandings), only
//     where it measures what this app scores you by, with your row's figure
//     fresh from this device and measured the same way
//     (utils/groups.js#boardSelfValue: the window's total, or the days
//     logged); the accounts you blocked, or who blocked you, left out, and
//     nobody on it until that is known (useChallengeBlocks). You
//     are added when the view hasn't caught up with your joining yet, unless
//     the challenge is invite only without you (its board never counts you);
//   - otherwise none: the screen shows your own figure.
//
//   const { kind, ranked, of, loading, partial, error, measure, status, answered, retry } = useChallengeBoard(…)
//   kind: 'group' | 'public' | 'none'; ranked: rankRows output, your row `you`
//     (a public board of hundreds: its top and you, utils/groups.js#rankPage)
//   of: how many a public board ranks, its top alone being read (none otherwise)
//   status: your own goal status (challengeSelfProgress) when you are in it
//   error: a group board's read error, or 'failed' when a public board's
//     AppView read, or who blocked you, didn't come back
//   answered: a public board's AppView answered (an empty board is then true)
//   retry: read the board again (a Try again after an error)
//
// `active` false reads nothing (a row you aren't in).
import { useMemo } from 'react'
import { challengeSelfProgress, entriesFor, spaceOf, useTrackers } from '../state/trackerStore.js'
import { boardSelfValue, notInvited, rankPage } from '../utils/groups.js'
import { useChallengeBlocks } from './useChallengeBlocks.js'
import { useChallengeStandings } from './useChallengeStandings.js'
import { useGroupBoard } from './useGroups.js'

export function useChallengeBoard(challenge, { myDid = null, joined = false, tracker = null, active = true, now = new Date() } = {}) {
  const store = useTrackers()
  const v = challenge?.value || null
  const space = challenge ? spaceOf(challenge) : null
  const blocks = useChallengeBlocks(active && !space ? myDid : null)
  const group = useGroupBoard(active && space ? challenge : null, myDid)
  const pub = useChallengeStandings(challenge, { enabled: active && !space, blocks, myDid })
  const status = joined && challenge ? challengeSelfProgress(challenge) : null
  const entries = tracker ? store.entriesByTracker?.[tracker.uri] || entriesFor(tracker.uri) : null
  const day = now.toDateString()

  const counted = !notInvited(challenge, myDid)
  const mine = joined ? boardSelfValue(v, { status, entries, now }) : null
  const ranked = useMemo(() => {
    if (space || !pub.rows.length) return []
    const rows = pub.rows.map((r) => ({ id: r.did, did: r.did, name: r.name, current: r.did === myDid && mine != null ? mine : r.current, you: !!myDid && r.did === myDid }))
    if (joined && counted && myDid && mine != null && !rows.some((r) => r.you)) rows.push({ id: myDid, did: myDid, name: 'You', current: mine, you: true })
    return rankPage(rows, v, { of: pub.of, place: pub.place })
  }, [space, pub.rows, pub.of, pub.place, myDid, mine, joined, counted, v, day]) // eslint-disable-line react-hooks/exhaustive-deps

  if (space) return { kind: 'group', ranked: group.ranked, loading: group.loading, partial: group.partial, error: group.error, measure: null, status, answered: false, retry: group.retry }
  if (!ranked.length) return { kind: 'none', ranked: [], loading: pub.loading, partial: false, error: pub.failed ? 'failed' : null, measure: pub.measure, status, answered: pub.answered, retry: pub.retry }
  return { kind: 'public', ranked, of: pub.of, loading: false, partial: false, error: null, measure: pub.measure, status, answered: true, retry: pub.retry }
}

export default useChallengeBoard
