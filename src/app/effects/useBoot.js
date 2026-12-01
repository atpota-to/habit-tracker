// useBoot: the init calls, exactly as the legacy Layout made them (data-map
// §5.2): once signed in with an agent and a DID, start the tracker store
// (paints the snapshot, attaches the connectivity listeners, flushes and
// loads), the notifications store and the background Spaces probe. Each is
// idempotent per DID, so StrictMode's double effects and a re-render are
// harmless. Sign-out (useAuth().logout) resets the stores and reloads.
//
// Notifications are read again when the app comes back to the foreground
// (at most once a minute), so the badge on You isn't frozen at launch; the
// tracker store's own foreground resync is useForegroundResync.
import { useEffect } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { initTrackers } from '../../state/trackerStore.js'
import { initNotifications, refreshNotifications } from '../../state/notificationStore.js'
import { initSpaces } from '../../state/spaceStore.js'
import { initGroups } from '../../state/groupStore.js'

const NOTIFICATIONS_MIN_MS = 60 * 1000

export function useBoot() {
  const { isAuthenticated, oauthClient, session } = useAuth()
  useEffect(() => {
    if (isAuthenticated && oauthClient?.agent && session?.did) {
      initTrackers(oauthClient.agent, session.did, session.handle)
      initNotifications(session.did)
      // Nothing waits on the Spaces probe: the app is complete on the public
      // network, and the space surfaces appear only if it comes back supported.
      initSpaces(oauthClient, session.did)
      // Atmosphere Groups wait on that probe (they need a PDS that serves
      // spaces) and stay off where the backend has them off.
      initGroups(oauthClient, session.did)
    }
  }, [isAuthenticated, oauthClient, session])

  useEffect(() => {
    if (!isAuthenticated || typeof document === 'undefined') return undefined
    let last = Date.now()
    const onVisible = () => {
      if (document.visibilityState !== 'visible' || Date.now() - last < NOTIFICATIONS_MIN_MS) return
      last = Date.now()
      refreshNotifications().catch(() => {})
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => document.removeEventListener('visibilitychange', onVisible)
  }, [isAuthenticated])
}

export default useBoot
