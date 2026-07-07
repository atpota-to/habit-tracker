import { useEffect, useRef } from 'react'
import { isWakeLockSupported } from '../utils/device.js'

// Hold a Screen Wake Lock while `active` is true, so the display doesn't sleep
// while the user is actively logging (a live stopwatch, a game scorecard, or any
// tracker with keep-awake on). Capability-detected and fully self-healing:
//
//   - requests `navigator.wakeLock.request('screen')` when active;
//   - the browser AUTO-RELEASES the lock whenever the tab is hidden, so we
//     re-acquire on `visibilitychange` when we become visible again and still
//     want it (mirrors the visibilitychange re-tick in SkyBackdrop.jsx);
//   - releases on deactivate / unmount;
//   - no-ops silently where unsupported or if the request is denied (a wake lock
//     is a nicety, never load-bearing).
export function useWakeLock(active) {
  const sentinelRef = useRef(null)
  // Keep the latest `active` readable inside the visibility listener without
  // re-subscribing it on every toggle.
  const activeRef = useRef(active)
  activeRef.current = active

  useEffect(() => {
    if (!isWakeLockSupported()) return

    let cancelled = false

    const acquire = async () => {
      if (sentinelRef.current) return
      try {
        const sentinel = await navigator.wakeLock.request('screen')
        if (cancelled || !activeRef.current) {
          // We deactivated while awaiting — drop it immediately.
          sentinel.release().catch(() => {})
          return
        }
        sentinelRef.current = sentinel
        // The OS/browser may release it on its own (backgrounding, low power);
        // clear our handle so a later re-acquire works.
        sentinel.addEventListener('release', () => {
          if (sentinelRef.current === sentinel) sentinelRef.current = null
        })
      } catch {
        /* denied / no user activation — a wake lock is optional, ignore */
      }
    }

    const release = () => {
      const s = sentinelRef.current
      sentinelRef.current = null
      if (s) s.release().catch(() => {})
    }

    const onVisible = () => {
      if (document.visibilityState === 'visible' && activeRef.current) acquire()
    }

    if (active) {
      acquire()
      document.addEventListener('visibilitychange', onVisible)
    }

    return () => {
      cancelled = true
      document.removeEventListener('visibilitychange', onVisible)
      release()
    }
  }, [active])
}

export default useWakeLock
