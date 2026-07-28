import { useState, useCallback } from 'react'
import { cx } from '../utils/grain.js'

// An <img> that fades in once it decodes, so a real photo eases over whatever
// sits beneath it instead of snapping in. Grain animates opacity and nothing
// else, so the fade is the vocabulary's `.g-fade` (no blur, no y-slide).
// Cache-warm images (already `complete` on mount) get it immediately — the
// animation is `both`-filled, so there is no flash either way. Reduced-motion
// users get the instant swap (durations are clamped globally).
export default function FadeImg({ className = '', onLoad, ...props }) {
  const [loaded, setLoaded] = useState(false)
  const ref = useCallback((node) => {
    if (node && node.complete) setLoaded(true)
  }, [])
  return (
    <img
      ref={ref}
      className={cx(loaded && 'g-fade', className)}
      onLoad={(e) => {
        setLoaded(true)
        onLoad?.(e)
      }}
      {...props}
    />
  )
}
