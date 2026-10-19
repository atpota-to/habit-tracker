import { useEffect, useState } from 'react'
import { segmentsFit } from '../utils/timeTracking.js'

let canvas = null
/** A label's width in px at a font (canvas measureText), or null where there is no canvas. */
function measure(text, font) {
  try {
    canvas = canvas || document.createElement('canvas')
    const ctx = canvas.getContext('2d')
    if (!ctx) return null
    ctx.font = font
    return ctx.measureText(String(text ?? '')).width
  } catch {
    return null
  }
}

/**
 * useTimeCategoryFit(ref, labels) → whether a time tracker's category choices
 * fit one segmented row in the element `ref` points at, every word on one
 * line (P6.4; the foot's picker). Beyond that the foot shows a Select: three
 * categories plus "No category" on a 390px phone, or names up to 40
 * characters, would wrap and hyphen-break inside their segments and make the
 * foot taller still.
 *
 * Measured, not guessed: the row's width (a ResizeObserver) against each
 * word's width in the segments' own type (`ui/Segmented.module.css`: display
 * 700, 16px on a phone and 15px from 1000px, 12px padding a side, 4px inside
 * a track narrower than 360px). Before the first measure it answers by
 * count alone, so the first paint is right for the common case.
 *
 * @param {{ current: Element|null }} ref
 * @param {string[]} labels  the choices' words, "No category" included
 */
export function useTimeCategoryFit(ref, labels = []) {
  const [width, setWidth] = useState(0)
  const [fontsReady, setFontsReady] = useState(0)
  useEffect(() => {
    const el = ref?.current
    if (!el) return undefined
    setWidth(el.clientWidth)
    if (typeof ResizeObserver === 'undefined') return undefined
    const ro = new ResizeObserver((entries) => {
      for (const e of entries) setWidth(Math.round(e.contentRect.width))
    })
    ro.observe(el)
    return () => ro.disconnect()
  }, [ref])
  // The web font changes every word's width once it lands.
  useEffect(() => {
    let live = true
    document.fonts?.ready?.then(() => live && setFontsReady((n) => n + 1)).catch(() => {})
    return () => {
      live = false
    }
  }, [])
  void fontsReady

  if (!width) return labels.length <= 3
  const desktop = typeof window !== 'undefined' && window.matchMedia?.('(min-width: 1000px)').matches
  const family = (typeof document !== 'undefined' && getComputedStyle(document.documentElement).getPropertyValue('--font-display').trim()) || 'sans-serif'
  const size = desktop ? 15 : 16
  const font = `700 ${size}px ${family}`
  const widths = labels.map((l) => measure(l, font))
  if (widths.some((w) => w == null)) return labels.length <= 3
  return segmentsFit(width, widths)
}

export default useTimeCategoryFit
