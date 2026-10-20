// useRouteFocus(): after a route change, move focus to the new screen's
// <main id="main"> (so the keyboard and a screen reader land on the page
// they opened), unless the screen already put focus inside itself (an
// autofocused field). Screens load lazily, so it waits a few frames for the
// real screen (not the loading fallback) to mount. The first page of a visit
// is left alone: focus starts at the top, at the skip link. Scrolling is
// React Router's ScrollRestoration (top on a push, restored on Back).
import { useEffect } from 'react'
import { useLocation } from 'react-router-dom'

const MAX_FRAMES = 90 // about a second and a half

export function focusMain() {
  const main = typeof document !== 'undefined' ? document.getElementById('main') : null
  if (!main) return false
  const active = document.activeElement
  if (active && active !== document.body && main.contains(active)) return true
  main.focus({ preventScroll: true })
  return true
}

// The last path a layout saw, and whether a focus move is still owed. Both
// are kept across layouts (a move from the Shell to a flow remounts the
// layout) and across StrictMode's effect re-run (its cleanup cancels the
// frame loop; the re-run picks the owed move up again).
let lastPath = null
let owed = false

export function useRouteFocus() {
  const { pathname } = useLocation()

  useEffect(() => {
    if (lastPath === null) lastPath = pathname
    if (lastPath !== pathname) {
      lastPath = pathname
      owed = true
    }
    if (!owed) return undefined
    let frame = 0
    let raf = 0
    const tick = () => {
      const main = document.getElementById('main')
      const ready = main && main.getAttribute('data-screen') !== 'loading'
      if (ready || frame++ > MAX_FRAMES) {
        owed = false
        focusMain()
        return
      }
      raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [pathname])
}

export default useRouteFocus
