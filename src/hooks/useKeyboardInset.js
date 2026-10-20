// useKeyboardInset() — the on-screen keyboard's height, as `--kb` on the root.
//
// iOS keeps the layout viewport where it was and shrinks only the visual one
// when the keyboard opens, so anything pinned to the bottom (a sheet's
// action row, a sticky bar) would sit under the keys. The inset read off
// visualViewport lets that CSS lift itself (`bottom: var(--kb, 0px)`). Under
// 120px it is a browser toolbar, not a keyboard. Mount it once, in whatever
// renders the bottom-pinned piece. Nothing mounts it yet (data-map §1.3:
// optional).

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
