// InviterPrompt: asks an account that is new here who invited it, where first
// run didn't (D-72): one that had set up already, on another device or a few
// days before, when it opened an invite. Once, over nothing else, while the
// answer could still count (utils/inviteTargets.js#shouldAskInviter); after
// that the question waits in Settings, as it does for an older account.
// Renders nothing.
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import { useAuth } from '../../hooks/useAuth.js'
import { markPendingAsked, pendingAsked } from '../../services/referralService.js'
import { useOnboarding } from '../../state/onboardingStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { shouldAskInviter } from '../../utils/inviteTargets.js'
import { isFlowPath } from '../../utils/permalinks.js'
import { openReferral, useOverlays } from '../overlays.js'

export default function InviterPrompt() {
  const { isAuthenticated } = useAuth()
  const { pendingReferrer, preferences } = useTrackers()
  const { open: settingUp } = useOnboarding()
  const overlays = useOverlays()
  const { pathname } = useLocation()
  const clear = isAuthenticated && !settingUp && !overlays.open.length && !isFlowPath(pathname)
  const onboardedAt = preferences?.value?.onboardedAt || null
  useEffect(() => {
    if (!clear || !shouldAskInviter({ pending: !!pendingReferrer?.did, onboardedAt, now: Date.now(), asked: pendingAsked() })) return
    markPendingAsked()
    openReferral(pendingReferrer)
  }, [clear, pendingReferrer, onboardedAt])
  return null
}
