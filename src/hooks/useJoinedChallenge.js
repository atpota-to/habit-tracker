// useJoinedChallenge(now, { trackers }): of every challenge you joined, the
// active one ending soonest (utils/homeModel.js#pickChallenge), or null.
// Yours come from the store; the rest are read as a challenge's page reads
// them (hooks/useChallengeRecord.js#readChallenge): a public one off its
// owner's PDS, and kept on this device so it still counts offline; one in a
// group space across the group's members, since a member who didn't create
// it holds nothing of it in their own repo. Home's rail asks for any of
// them; the check-in summary passes `trackers` (a Set of tracker URIs it
// answered) to ask only for the challenges those trackers count in, so an
// ended or upcoming one on the same tracker can't hide the active one.
//
//   const picked = useJoinedChallenge(now, { trackers: answeredUris })
//   picked: { participation, challenge } | null
import { useEffect } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { phaseOf } from '../utils/groups.js'
import { pickChallenge } from '../utils/homeModel.js'
import { useAuth } from './useAuth.js'
import { cachedChallenge, readChallenge, useChallengeReads } from './useChallengeRecord.js'
import { useTakenDown } from './useModerated.js'

export function useJoinedChallenge(now, { trackers = null } = {}) {
  const { participations, challenges } = useTrackers()
  const { oauthClient, session } = useAuth()
  const did = session?.did || null
  useChallengeReads()
  const joined = (participations || []).filter((p) => !trackers || trackers.has(p.value?.tracker))
  const local = (uri) => (challenges || []).find((c) => c.uri === uri) || null
  const key = [...new Set(joined.map((p) => p.value?.challenge).filter((u) => u && !local(u)))].sort().join(' ')
  // One a moderator hid, or whose maker isn't shown, is never the one picked (D-66).
  const down = useTakenDown(did, key ? key.split(' ') : [])
  const parts = joined.filter((p) => !down.has(p.value?.challenge))
  useEffect(() => {
    if (!key) return
    // Once a session each (readChallenge dedupes); one that couldn't be read is tried on the next visit.
    for (const uri of key.split(' ')) readChallenge(uri, { oauthClient, did })
  }, [key, oauthClient, did])
  return pickChallenge(parts, (uri) => local(uri) || cachedChallenge(uri, did) || null, (v) => phaseOf(v, now))
}

export default useJoinedChallenge
