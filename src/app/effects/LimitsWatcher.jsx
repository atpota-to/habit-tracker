// LimitsWatcher: keeps what this device knows of the free limits (D-42) fresh,
// whatever page is open. It asks the server at sign-in, and again as the app
// comes back to the front once the last answer is RECHECK_MS old
// (hooks/useSupportInfo.js keeps each answer, state/limitsStore.js). While
// limits are in force it also says which challenges are over, so a tracker
// made to join one counts again. Renders nothing.
import { useEffect, useMemo } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { useChallengeList } from '../../hooks/useChallengeList.js'
import { readSupportStatus, supportReadAge } from '../../hooks/useSupportInfo.js'
import { useMinute } from '../../hooks/useMinute.js'
import { setChallengesOver } from '../../state/limitsStore.js'
import { useRoom } from '../../state/trackerStore.js'
import { challengesOver } from '../../utils/groups.js'

const RECHECK_MS = 10 * 60 * 1000

function ChallengesOver() {
  const now = useMinute()
  const { items } = useChallengeList(now)
  const over = useMemo(() => challengesOver(items, now), [items, now])
  useEffect(() => setChallengesOver(over), [over])
  return null
}

export default function LimitsWatcher() {
  const { oauthClient, isAuthenticated, session } = useAuth()
  const { limits } = useRoom()
  const did = session?.did || null
  useEffect(() => {
    if (!isAuthenticated || !did) return undefined
    readSupportStatus(oauthClient)
    const onVisible = () => {
      if (document.visibilityState === 'visible' && supportReadAge() > RECHECK_MS) readSupportStatus(oauthClient)
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => document.removeEventListener('visibilitychange', onVisible)
  }, [isAuthenticated, did, oauthClient])
  return isAuthenticated && limits ? <ChallengesOver /> : null
}
