// Connects the version service to live app state. Auto-refresh should never yank
// the page out from under someone mid-task, so we mark the app "busy" while auth
// is still initialising, a flow is on screen (a check-in, New tracker, an
// editor: utils/permalinks.js#isFlowPath), first run is showing (it is not a
// route, so the root says so with `firstRun`), or an overlay holds a draft
// (`busy`, from app/overlays.js); the service defers any pending reload until
// that clears (data-map §5.5). Mount once from the app root. Navigating also
// nudges a deferred reload through.
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'
import { useAuth } from './useAuth.js'
import { isFlowPath } from '../utils/permalinks.js'
import { setBusy, applyPendingReload } from '../utils/versionService.js'

export function useAppUpdater({ firstRun = false, busy: draft = false } = {}) {
  const { isReady } = useAuth()
  const { pathname } = useLocation()
  const busy = !isReady || isFlowPath(pathname, { firstRun, busy: draft })

  useEffect(() => {
    setBusy(busy)
  }, [busy])

  useEffect(() => {
    applyPendingReload()
  }, [pathname])
}
