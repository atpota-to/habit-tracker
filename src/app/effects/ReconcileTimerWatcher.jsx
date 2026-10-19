// ReconcileTimerWatcher: one toast per double stop (the same clock stopped on
// two devices: two sessions sharing a startedAt), "A timer was stopped on two
// devices" with Resolve, which opens the tracker's page (where P6.4 puts the
// resolver). Latched per `trackerUri::startedAt`, so a resync seeing the
// same conflict again stays quiet. Renders nothing.
import { useEffect, useRef } from 'react'
import { useTimerConflicts } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openTracker } from '../nav.js'

export default function ReconcileTimerWatcher() {
  const conflicts = useTimerConflicts()
  const seen = useRef(new Set())

  useEffect(() => {
    const fresh = (conflicts || []).filter((c) => !seen.current.has(`${c.trackerUri}::${c.startedAt}`))
    if (!fresh.length) return
    for (const c of fresh) seen.current.add(`${c.trackerUri}::${c.startedAt}`)
    const uri = fresh[0].trackerUri
    pushToast('A timer was stopped on two devices', 'info', 8000, { label: 'Resolve', onAction: () => openTracker(uri) })
  }, [conflicts])

  return null
}
