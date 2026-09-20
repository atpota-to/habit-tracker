import { useEffect, useState } from 'react'
import { DESKTOP_PX } from './constants.js'

/**
 * useDesktop — true at ≥1000px, the one breakpoint Multitrack has
 * (docs/multitrack.md §C.2).
 *
 * It exists inside `mt/` so a presentational primitive can answer "am I the
 * phone shape or the desktop shape?" without importing from `src/hooks`,
 * `src/state` or `src/services`. It agrees with `hooks/useIsMobile.js`
 * (`max-width: 999px`) by construction — both read the same line, which
 * `sheetRoutes.classifyLocation` also uses to route sheet-vs-page. Keep the
 * two in step.
 *
 * SSR / first paint: returns false until the effect runs, so the phone shape
 * is the assumption. A component that must not flip (the shell knows the
 * answer already) can pass its own value down instead — `TopBar` takes a
 * `desktop` prop for exactly that.
 */
export function useDesktop() {
  const [is, setIs] = useState(() => {
    if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
    try {
      return window.matchMedia(`(min-width: ${DESKTOP_PX}px)`).matches
    } catch {
      return false
    }
  })

  useEffect(() => {
    if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return undefined
    let mq
    try {
      mq = window.matchMedia(`(min-width: ${DESKTOP_PX}px)`)
    } catch {
      return undefined
    }
    const on = (e) => setIs(e.matches)
    setIs(mq.matches)
    // Safari < 14 only has the deprecated listener API.
    if (mq.addEventListener) mq.addEventListener('change', on)
    else mq.addListener(on)
    return () => {
      if (mq.removeEventListener) mq.removeEventListener('change', on)
      else mq.removeListener(on)
    }
  }, [])

  return is
}

export default useDesktop
