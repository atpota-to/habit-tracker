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
const THRESHOLD = 68
const MAX = 108
const RESIST = 0.5

export default function PullToRefresh({ onRefresh, children }) {
  const wrapRef = useRef(null)
  const startY = useRef(null)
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
      if (dy <= 0) {
        if (pullRef.current) setP(0)
        return
      }
      setP(Math.min(MAX, dy * RESIST))
      if (e.cancelable) e.preventDefault()
    }
    const onEnd = async () => {
      if (startY.current == null) return
      startY.current = null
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
