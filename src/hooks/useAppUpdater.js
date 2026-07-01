// Connects the version service to live app state. Auto-refresh should never yank
// the page out from under someone mid-task, so we mark the app "busy" while auth
// is still initialising or a create/detail sheet is open (possible unsaved input);
// the service defers any pending reload until that clears. Mount once from the
// shell (Layout). Navigating also nudges a deferred reload through.
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import { useAuth } from './useAuth.js'
import { useUI } from '../state/uiStore.js'
import { setBusy, applyPendingReload } from '../utils/versionService.js'

export function useAppUpdater() {
  const { isReady } = useAuth()
  const { sheet } = useUI()
  const { pathname } = useLocation()
  const busy = !isReady || !!sheet

  useEffect(() => {
    setBusy(busy)
  }, [busy])

  useEffect(() => {
    applyPendingReload()
  }, [pathname])
}
