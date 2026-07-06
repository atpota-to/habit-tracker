import { useRef, useEffect } from 'react'
import { useTimerConflicts } from '../state/trackerStore.js'
import { openReconcileTimer } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'

// When a multi-device double-stop is detected (the same running clock stopped on
// two devices → two sessions sharing a startedAt), nudge the user once with a
// toast that opens the resolver. Latches per conflict key so a background resync
// re-observing the same conflict doesn't re-nag. The durable path (a card in the
// tracker's detail) covers a missed toast. Renders nothing.
export default function ReconcileTimerWatcher() {
  const conflicts = useTimerConflicts()
  const seen = useRef(new Set())

  useEffect(() => {
    const fresh = conflicts.filter((c) => !seen.current.has(`${c.trackerUri}::${c.startedAt}`))
    if (fresh.length === 0) return
    for (const c of fresh) seen.current.add(`${c.trackerUri}::${c.startedAt}`)
    pushToast('A timer was stopped on two devices', 'info', 8000, { label: 'Resolve', onAction: openReconcileTimer })
  }, [conflicts])

  return null
}
