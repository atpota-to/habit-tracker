import { useEffect, useRef, useState } from 'react'

// Measure a container's width so an SVG chart can render at real pixel size
// (crisp axes/text, no distortion). Returns [ref, width]; attach the ref to a
// block-level wrapper and render the chart once width > 0.
export function useChartWidth() {
  const ref = useRef(null)
  const [width, setWidth] = useState(0)
  useEffect(() => {
    const el = ref.current
    if (!el || typeof ResizeObserver === 'undefined') {
      if (el) setWidth(el.clientWidth)
      return
    }
    const ro = new ResizeObserver((entries) => {
      for (const e of entries) setWidth(Math.round(e.contentRect.width))
    })
    ro.observe(el)
    setWidth(el.clientWidth)
    return () => ro.disconnect()
  }, [])
  return [ref, width]
}
