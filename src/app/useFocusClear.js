// useFocusClear(boxes, on): while `on`, a control that takes keyboard focus
// behind something drawn over the page (the running clock strip, a toast
// that stays) is scrolled clear of it, with a 24px gap (WCAG 2.4.11, focus
// not obscured), whatever scroll padding its page set for its own bars: a
// sticky foot that grows under a toast reaches 16px above it, and the ring
// draws 5px outside the control.
// `boxes()` returns the elements to clear; one in the top half of the window
// clears the control above it, one in the bottom half below it. A control
// inside something fixed or sticky (the tab bar, a sticky foot, a sheet) is
// left alone: scrolling the page would not move it.
//
//   useFocusClear(() => [ref.current], shown)
import { useEffect, useRef } from 'react'

const GAP = 24

// Is `el` inside something fixed or sticky? Scrolling the page would not move it.
export function inFixed(el) {
  for (let n = el; n && n !== document.body; n = n.parentElement) {
    const pos = getComputedStyle(n).position
    if (pos === 'fixed' || pos === 'sticky') return true
  }
  return false
}

export function useFocusClear(boxes, on) {
  const get = useRef(boxes)
  get.current = boxes
  useEffect(() => {
    if (!on) return undefined
    const onFocus = (e) => {
      const el = e.target
      if (!(el instanceof Element)) return
      requestAnimationFrame(() => {
        if (document.activeElement !== el || !el.matches(':focus-visible') || inFixed(el)) return
        for (const box of get.current() || []) {
          if (!box || box.contains(el)) continue
          const b = box.getBoundingClientRect()
          if (!b.height) continue
          // Measured again for each box: clearing one may have scrolled.
          const r = el.getBoundingClientRect()
          if (r.right <= b.left || r.left >= b.right) continue
          const atTop = b.top < window.innerHeight / 2
          if (atTop && r.top - GAP < b.bottom) window.scrollBy(0, r.top - b.bottom - GAP)
          else if (!atTop && r.bottom + GAP > b.top) window.scrollBy(0, r.bottom - b.top + GAP)
        }
      })
    }
    document.addEventListener('focusin', onFocus)
    return () => document.removeEventListener('focusin', onFocus)
  }, [on])
}
