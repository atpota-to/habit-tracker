import { useRef, useState, useEffect } from 'react'
import { RefreshCw } from 'lucide-react'
import { haptic } from '../utils/haptics.js'

// Native-style pull-to-refresh for the document-scrolled pages. Only engages when
// the page is already scrolled to the top and the finger drags DOWN; the content
// follows with resistance, and releasing past the threshold runs onRefresh while a
// spinner shows. Touch listeners are attached natively (non-passive) so the pull
// can preventDefault the browser's own overscroll — React's synthetic touch
// handlers are passive and can't. No-ops on non-touch/desktop.
//
// GRAIN: the indicator is a strip that OPENS to reveal the mark (the height is
// the animation — no fade, no blur, no spinner glow). The mark turns with the
// pull and spins while the refresh runs.
//
// IT TAKES INTENT. The pull used to answer the first downward pixel at the top
// of a page — every list here is built from rows you drag, so a lazy thumb, a
// mis-aimed swipe or the tail of a fling all opened it, and the page jumped
// under a finger that meant something else. Two gates now, the same shape as
// the mechanics' own (docs/grain.md §D): SLOP, so nothing moves until the
// finger has committed real distance, and an AXIS LOCK decided once at that
// moment — a gesture that isn't decisively downward is not a pull and is never
// reconsidered for the rest of the touch.
const THRESHOLD = 68
const MAX = 108
const RESIST = 0.5
// The gate, in raw finger pixels. The mechanics use 4px because they answer a
// drag ALONG a row; this one has to out-wait a scroll and a mis-swipe, and it
// costs nothing — the distance is subtracted, so the strip still opens from
// zero at the moment it takes over.
const SLOP = 14
// ...and it has to be a DOWNWARD gesture: at the gate, dy must beat |dx| by
// half again, or the touch belongs to something else (a horizontal scrub, a
// card swipe) and is abandoned outright.
const AXIS_BIAS = 1.5

export default function PullToRefresh({ onRefresh, children }) {
  const wrapRef = useRef(null)
  const startY = useRef(null)
  const startX = useRef(0)
  // null = still deciding, true = this touch is a pull, false = it never is
  const isPull = useRef(null)
  const pullRef = useRef(0)
  const busyRef = useRef(false)
  const onRefreshRef = useRef(onRefresh)
  onRefreshRef.current = onRefresh
  const [pull, setPull] = useState(0)
  const [busy, setBusy] = useState(false)
  const [settling, setSettling] = useState(false)

  useEffect(() => {
    const el = wrapRef.current
    if (!el) return
    const setP = (v) => {
      pullRef.current = v
      setPull(v)
    }
    const onStart = (e) => {
      if (busyRef.current || e.touches.length !== 1) {
        startY.current = null
        return
      }
      startY.current = window.scrollY <= 0 ? e.touches[0].clientY : null
      startX.current = e.touches[0].clientX
      isPull.current = null
      setSettling(false)
    }
    const onMove = (e) => {
      if (startY.current == null || busyRef.current) return
      if (window.scrollY > 0) {
        startY.current = null
        if (pullRef.current) setP(0)
        return
      }
      const dy = e.touches[0].clientY - startY.current
      const dx = e.touches[0].clientX - startX.current

      // Decide once, at the gate, and live with it: re-deciding every move is
      // what let a drifting horizontal drag turn into a pull halfway through.
      if (isPull.current == null) {
        if (dy < SLOP && Math.abs(dx) < SLOP) return
        isPull.current = dy >= SLOP && dy > Math.abs(dx) * AXIS_BIAS
        if (!isPull.current) {
          startY.current = null
          if (pullRef.current) setP(0)
          return
        }
      }

      // past the gate the strip opens from zero, so the content meets the
      // finger where it committed rather than jumping the slop
      const travel = dy - SLOP
      if (travel <= 0) {
        if (pullRef.current) setP(0)
        return
      }
      setP(Math.min(MAX, travel * RESIST))
      if (e.cancelable) e.preventDefault()
    }
    const onEnd = async () => {
      if (startY.current == null) return
      startY.current = null
      isPull.current = null
      setSettling(true)
      if (pullRef.current >= THRESHOLD && !busyRef.current) {
        busyRef.current = true
        setBusy(true)
        setP(THRESHOLD * 0.72)
        haptic('medium')
        try {
          await onRefreshRef.current?.()
        } catch {
          /* leave errors to the page's own handling */
        }
        busyRef.current = false
        setBusy(false)
      }
      setP(0)
    }
    el.addEventListener('touchstart', onStart, { passive: true })
    el.addEventListener('touchmove', onMove, { passive: false })
    el.addEventListener('touchend', onEnd, { passive: true })
    el.addEventListener('touchcancel', onEnd, { passive: true })
    return () => {
      el.removeEventListener('touchstart', onStart)
      el.removeEventListener('touchmove', onMove)
      el.removeEventListener('touchend', onEnd)
      el.removeEventListener('touchcancel', onEnd)
    }
  }, [])

  return (
    <div ref={wrapRef}>
      <div
        style={{ height: pull, overflow: 'hidden', display: 'flex', alignItems: 'center', justifyContent: 'center' }}
        aria-hidden="true"
      >
        <RefreshCw
          size={18}
          className={busy ? 'g-dim g-spin' : 'g-dim'}
          style={busy ? undefined : { transform: `rotate(${pull * 3}deg)` }}
        />
      </div>
      <div
        style={{
          transform: `translateY(${pull}px)`,
          transition: settling ? 'transform 0.18s var(--ease-out)' : 'none',
        }}
      >
        {children}
      </div>
    </div>
  )
}
