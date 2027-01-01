// useFriendsPull({ onRefresh, enabled }): pull to refresh for the Friends
// feed (data-map §6.9), and a fresh read when the app comes back after a
// while away.
//
//   const pull = useFriendsPull({ onRefresh: feed.refresh })
//   pull.phase   'idle' | 'pulling' | 'armed' | 'refreshing'
//   pull.offset  how far the page is pulled, in px (0 when idle)
//
// - Touch only: a drag down from the very top of the page past THRESHOLD
//   arms it, letting go refreshes. A drag that starts anywhere but the top,
//   goes up first, or turns into a scroll does nothing, and neither does one
//   in a sheet over the page. Listeners are passive, so scrolling never
//   waits on them.
// - The browser's own pull-to-refresh (a page reload) is turned off while
//   Friends is open (Friends.module.css, `overscroll-behavior-y`).
// - Coming back to the app after AWAY_MS or more refreshes as well, so a
//   feed left open in the background isn't stale; that is also the way to a
//   fresh read with no gesture at all (WCAG 2.5.1).
import { useEffect, useRef, useState } from 'react'

export const THRESHOLD = 64
const MAX = 96
export const AWAY_MS = 2 * 60 * 1000

export function useFriendsPull({ onRefresh, enabled = true } = {}) {
  const [view, setView] = useState({ phase: 'idle', offset: 0 })
  const run = useRef(onRefresh)
  run.current = onRefresh
  const live = useRef({ phase: 'idle', startY: null, startX: null })

  useEffect(() => {
    if (!enabled || typeof window === 'undefined') return undefined
    const coarse = window.matchMedia?.('(pointer: coarse)').matches
    const set = (phase, offset = 0) => {
      live.current.phase = phase
      setView((v) => (v.phase === phase && v.offset === offset ? v : { phase, offset }))
    }
    const refresh = async () => {
      set('refreshing', THRESHOLD / 2)
      try {
        await run.current?.()
      } finally {
        set('idle')
      }
    }

    const onStart = (e) => {
      const r = live.current
      if (r.phase === 'refreshing' || e.touches.length !== 1 || window.scrollY > 0 || e.target?.closest?.('[data-overlay]')) {
        r.startY = null
        return
      }
      r.startY = e.touches[0].clientY
      r.startX = e.touches[0].clientX
    }
    const onMove = (e) => {
      const r = live.current
      if (r.startY == null) return
      const dy = e.touches[0].clientY - r.startY
      const dx = Math.abs(e.touches[0].clientX - r.startX)
      if (dy <= 0 || window.scrollY > 0 || dx > dy) {
        r.startY = null
        if (r.phase !== 'idle') set('idle')
        return
      }
      const offset = Math.min(MAX, Math.round(dy * 0.5))
      set(offset >= THRESHOLD ? 'armed' : 'pulling', offset)
    }
    const onEnd = () => {
      const r = live.current
      r.startY = null
      if (r.phase === 'armed') refresh()
      else if (r.phase === 'pulling') set('idle')
    }

    let hiddenAt = null
    const onVisible = () => {
      if (document.visibilityState === 'hidden') {
        hiddenAt = Date.now()
        return
      }
      if (hiddenAt != null && Date.now() - hiddenAt >= AWAY_MS && live.current.phase === 'idle') refresh()
      hiddenAt = null
    }

    if (coarse) {
      window.addEventListener('touchstart', onStart, { passive: true })
      window.addEventListener('touchmove', onMove, { passive: true })
      window.addEventListener('touchend', onEnd, { passive: true })
      window.addEventListener('touchcancel', onEnd, { passive: true })
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      window.removeEventListener('touchstart', onStart)
      window.removeEventListener('touchmove', onMove)
      window.removeEventListener('touchend', onEnd)
      window.removeEventListener('touchcancel', onEnd)
      document.removeEventListener('visibilitychange', onVisible)
    }
  }, [enabled])

  return view
}

export default useFriendsPull
