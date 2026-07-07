import { useEffect, useRef, useState } from 'react'

// A single-line label that auto-scrolls as a repeating ticker tape ONLY when its
// text is too wide for the space (otherwise it sits static). Used for the tracker
// sheet's header config line, where "TIME · TIMER · 2 CATEGORIES · …" outgrows the
// row. Measures content vs. viewport and, on overflow, renders two copies in a
// track that translates by exactly one copy for a seamless loop; speed is constant
// (~40px/s) so long strings don't whip past.
const SPEED = 40 // px per second

export default function Ticker({ text, className = '' }) {
  const viewRef = useRef(null)
  const segRef = useRef(null)
  const [scroll, setScroll] = useState(false)
  const [dur, setDur] = useState(12)

  useEffect(() => {
    const measure = () => {
      const v = viewRef.current
      const s = segRef.current
      if (!v || !s) return
      const segW = s.scrollWidth
      const over = segW > v.clientWidth + 1
      setScroll(over)
      if (over) setDur(Math.max(6, segW / SPEED))
    }
    measure()
    let ro
    if (typeof ResizeObserver !== 'undefined') {
      ro = new ResizeObserver(measure)
      if (viewRef.current) ro.observe(viewRef.current)
      if (segRef.current) ro.observe(segRef.current)
    }
    return () => ro?.disconnect()
  }, [text])

  return (
    <div ref={viewRef} className={`ticker${scroll ? ' is-scrolling' : ''} ${className}`.trim()}>
      <div className="ticker-track" style={scroll ? { '--ticker-duration': `${dur}s` } : undefined}>
        <span ref={segRef} className="ticker-seg">
          {text}
        </span>
        {scroll && (
          <span className="ticker-seg" aria-hidden="true">
            {text}
          </span>
        )}
      </div>
    </div>
  )
}
