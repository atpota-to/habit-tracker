// ReconcileTimerWatcher: one toast per double stop (the same clock stopped on
// two devices: two sessions sharing a startedAt), "A timer was stopped on two
// devices" with Resolve, which opens the tracker's page (where P6.4 puts the
// resolver) with `state.focus = 'reconcile'`, so the page hands focus to the
// card ("Stopped on two devices") on arrival rather than to its top.
// Latched per `trackerUri::startedAt`, so a resync seeing the
// same conflict again stays quiet. Held back while that tracker's page is
// open, which shows the card itself (Resolve would go nowhere). Renders nothing.
import { useEffect, useRef } from 'react'
import { useLocation } from 'react-router-dom'
import { useTimerConflicts } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { go, trackerPath } from '../nav.js'

const bare = (p) => String(p || '').replace(/\/+$/, '')

export default function ReconcileTimerWatcher() {
  const conflicts = useTimerConflicts()
  const { pathname } = useLocation()
  const seen = useRef(new Set())

  useEffect(() => {
    const fresh = (conflicts || []).filter((c) => !seen.current.has(`${c.trackerUri}::${c.startedAt}`))
    if (!fresh.length) return
    for (const c of fresh) seen.current.add(`${c.trackerUri}::${c.startedAt}`)
    const away = fresh.filter((c) => bare(trackerPath(c.trackerUri)) !== bare(pathname))
    if (!away.length) return
    const uri = away[0].trackerUri
    pushToast('A timer was stopped on two devices', 'info', 8000, { label: 'Resolve', onAction: () => go(trackerPath(uri), { state: { focus: 'reconcile' } }) })
    // The path is read when a conflict arrives, not watched: moving pages never toasts.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [conflicts])

  return null
}
