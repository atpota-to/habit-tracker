// Connects the version service to live app state. Auto-refresh should never yank
// the page out from under someone mid-task, so we mark the app "busy" while auth
// is still initialising or a flow page is open (the wizard, a composer, an
// editor: possible unsaved input — utils/sheetRoutes.js#isFlowPath);
// the service defers any pending reload until that clears. Mount once from the
// shell (Layout). Navigating also nudges a deferred reload through.
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import { useAuth } from './useAuth.js'
import { isFlowPath } from '../utils/sheetRoutes.js'
import { setBusy, applyPendingReload } from '../utils/versionService.js'

export function useAppUpdater() {
  const { isReady } = useAuth()
  const { pathname } = useLocation()
  const busy = !isReady || isFlowPath(pathname)

  useEffect(() => {
    setBusy(busy)
  }, [busy])

  useEffect(() => {
    applyPendingReload()
  }, [pathname])
}
