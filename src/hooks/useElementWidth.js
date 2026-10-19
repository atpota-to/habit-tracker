import { useEffect, useState } from 'react'

/**
 * useElementWidth(ref) → the element's content width in whole px (0 until it
 * is measured), kept current by a ResizeObserver. For a chart drawn at its
 * real pixel size: render it once the width is above 0. Without
 * ResizeObserver it reads the width once.
 *
 * Salvaged from the legacy `components/charts/useChartWidth.js`, which made
 * its own ref; this one takes the caller's.
 *
 * @param {{ current: Element|null }} ref
 */
export function useElementWidth(ref) {
  const [width, setWidth] = useState(0)
  useEffect(() => {
    const el = ref?.current
    if (!el || typeof ResizeObserver === 'undefined') {
      if (el) setWidth(el.clientWidth)
      return undefined
    }
    const ro = new ResizeObserver((entries) => {
      for (const e of entries) setWidth(Math.round(e.contentRect.width))
    })
    ro.observe(el)
    setWidth(el.clientWidth)
    return () => ro.disconnect()
  }, [ref])
  return width
}

export default useElementWidth
