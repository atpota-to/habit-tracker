import { useState, useCallback } from 'react'

// An <img> that fades in once it decodes, so a real photo eases over the solid
// placeholder beneath it instead of snapping in. Cache-warm images (already
// `complete` on mount) are shown immediately — no flash. Reduced-motion users
// get the instant swap (the transition is zeroed globally).
export default function FadeImg({ className = '', onLoad, ...props }) {
  const [loaded, setLoaded] = useState(false)
  const ref = useCallback((node) => {
    if (node && node.complete) setLoaded(true)
  }, [])
  return (
    <img
      ref={ref}
      className={`img-fade${loaded ? ' is-loaded' : ''}${className ? ` ${className}` : ''}`}
      onLoad={(e) => {
        setLoaded(true)
        onLoad?.(e)
      }}
      {...props}
    />
  )
}
