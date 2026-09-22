// useKeyboardInset() — the on-screen keyboard's height, as `--kb` on the root.
//
// iOS keeps the layout viewport where it was and shrinks only the visual one
// when the keyboard opens, so a sticky dock would sit under the keys and a
// page's primary with it. The inset read off visualViewport lifts the dock
// (`.mt-dock { bottom: var(--kb) }`, 03-chrome.css) and pads the page for it
// (02-layout.css). Under 120px it is a browser toolbar, not a keyboard.
// Mounted once by whoever renders a dock: the shell, and the landing page.

import { useEffect } from 'react'

export function useKeyboardInset() {
  useEffect(() => {
    const vv = typeof window !== 'undefined' ? window.visualViewport : null
    if (!vv) return undefined
    const root = document.documentElement
    const measure = () => {
      const inset = Math.max(0, window.innerHeight - vv.height - vv.offsetTop)
      root.style.setProperty('--kb', inset > 120 ? `${Math.round(inset)}px` : '0px')
    }
    vv.addEventListener('resize', measure)
    vv.addEventListener('scroll', measure)
    measure()
    return () => {
      vv.removeEventListener('resize', measure)
      vv.removeEventListener('scroll', measure)
      root.style.removeProperty('--kb')
    }
  }, [])
}

export default useKeyboardInset
