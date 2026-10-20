// useJoinedChallenge(now, { trackers }): of every challenge you joined, the
// active one ending soonest (utils/homeModel.js#pickChallenge), or null.
// Yours come from the store; the rest are read off their owners' PDSes
// (hooks/useHomeChallenges). Home's rail asks for any of them; the check-in
// summary passes `trackers` (a Set of tracker URIs it answered) to ask only
// for the challenges those trackers count in, so an ended or upcoming one on
// the same tracker can't hide the active one.
//
//   const picked = useJoinedChallenge(now, { trackers: answeredUris })
//   picked: { participation, challenge } | null
import { useTrackers } from '../state/trackerStore.js'
import { challengeLifecycle } from '../utils/challenge.js'
import { pickChallenge } from '../utils/homeModel.js'
import { useHomeChallenges } from './useHomeChallenges.js'

export function useJoinedChallenge(now, { trackers = null } = {}) {
  const { participations, challenges } = useTrackers()
  const parts = (participations || []).filter((p) => !trackers || trackers.has(p.value?.tracker))
  const local = (uri) => (challenges || []).find((c) => c.uri === uri) || null
  const remoteUris = parts.map((p) => p.value?.challenge).filter((u) => u && !local(u))
  const remote = useHomeChallenges(remoteUris)
  return pickChallenge(parts, (uri) => local(uri) || remote.get(uri) || null, (v) => challengeLifecycle(v, now))
}

export default useJoinedChallenge
