// Connects the version service to live app state. Auto-refresh should never yank
// the page out from under someone mid-task, so we mark the app "busy" while auth
// is still initialising or a flow page is open (the wizard, a composer, an
// editor: possible unsaved input — utils/permalinks.js#isFlowPath for the new
// flows, and #isLegacyFlowPath for the legacy UI's until the swap deletes it);
// the service defers any pending reload until that clears. Mount once from the
// shell (Layout). Navigating also nudges a deferred reload through.
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import { useAuth } from './useAuth.js'
import { isFlowPath, isLegacyFlowPath } from '../utils/permalinks.js'
import { setBusy, applyPendingReload } from '../utils/versionService.js'

export function useAppUpdater() {
  const { isReady } = useAuth()
  const { pathname } = useLocation()
  const busy = !isReady || isFlowPath(pathname) || isLegacyFlowPath(pathname)

  useEffect(() => {
    setBusy(busy)
  }, [busy])

  useEffect(() => {
    applyPendingReload()
  }, [pathname])
}
