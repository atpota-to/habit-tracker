import { useSyncExternalStore } from 'react'

// True below the desktop breakpoint (matches 11-desktop.css's 1000px switch).
// Drives the coexist-by-entry-point gate: record permalinks open as bottom-sheets
// on mobile but render as standalone pages on desktop.
const QUERY = '(max-width: 999px)'

function subscribe(cb) {
  if (typeof window === 'undefined' || !window.matchMedia) return () => {}
  const mql = window.matchMedia(QUERY)
  // Safari <14 only supports addListener.
  if (mql.addEventListener) mql.addEventListener('change', cb)
  else mql.addListener(cb)
  return () => {
    if (mql.removeEventListener) mql.removeEventListener('change', cb)
    else mql.removeListener(cb)
  }
}

function getSnapshot() {
  if (typeof window === 'undefined' || !window.matchMedia) return true
  return window.matchMedia(QUERY).matches
}

export function useIsMobile() {
  return useSyncExternalStore(subscribe, getSnapshot, () => true)
}
