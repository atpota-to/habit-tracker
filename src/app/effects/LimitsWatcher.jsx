// LimitsWatcher: keeps what this device knows of the free limits (D-43) fresh,
// whatever page is open. It asks the server at sign-in, and again as the app
// comes back to the front once the last answer is RECHECK_MS old
// (hooks/useSupportInfo.js keeps each answer, state/limitsStore.js). While
// limits are in force it also says which challenges are over, so a tracker
// made to join one counts again. And it says so when a friend you invited
// starts to count, or earns you time as a supporter (D-78): what was heard
// last is kept beside the limits (utils/invites.js#inviteNews), and a check-in
// that holds toasts holds this one too. Renders nothing.
import { useEffect, useMemo } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { useChallengeList } from '../../hooks/useChallengeList.js'
import { readSupportStatus, supportReadAge, useSupportReading } from '../../hooks/useSupportInfo.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useCelebrationsHeld } from '../../state/celebrationStore.js'
import { getLimitsState, keepInvited, setChallengesOver } from '../../state/limitsStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useRoom } from '../../state/trackerStore.js'
import { challengesOver } from '../../utils/groups.js'
import { inviteMark, inviteNews } from '../../utils/invites.js'
import { openInvites } from '../nav.js'

const RECHECK_MS = 10 * 60 * 1000

function ChallengesOver() {
  const now = useMinute()
  const { items } = useChallengeList(now)
  const over = useMemo(() => challengesOver(items, now), [items, now])
  useEffect(() => setChallengesOver(over), [over])
  return null
}

function InviteNews({ did }) {
  const { invites } = useSupportReading()
  const held = useCelebrationsHeld()
  useEffect(() => {
    if (!invites || held) return
    const news = inviteNews(getLimitsState().reading?.invited || null, invites)
    keepInvited(did, inviteMark(invites))
    if (news) pushToast(news, 'success', 10000, { label: 'See it', onAction: openInvites })
  }, [invites, held, did])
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
  if (!isAuthenticated || !did) return null
  return (
    <>
      {limits && <ChallengesOver />}
      <InviteNews did={did} />
    </>
  )
}
