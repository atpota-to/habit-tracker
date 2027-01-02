// A text field that Tab lands on, shown whole above a page's sticky foot.
import { useCallback, useEffect, useRef } from 'react'

const TEXT_FIELD = 'textarea, input[type="text"]'

/**
 * A form's `onFocus` on a page with a foot of its own (Edit profile, an
 * update being written): a text field that keyboard focus lands on is shown
 * whole, clear of the foot (WCAG 2.4.11). The browser scrolls only the
 * caret into view, so a long box's first line can show while the rest of
 * its box, and the ring round it, sit under the foot. Once Tab lands on
 * one, the field (its label, its box and the lines under it) is scrolled
 * into the page's scroll padding when it fits there, else its box. It
 * waits a frame, for the browser's own scroll. A tap or a click never
 * scrolls.
 */
export function useRevealField() {
  const pointer = useRef(false)
  useEffect(() => {
    const down = () => (pointer.current = true)
    const key = () => (pointer.current = false)
    window.addEventListener('pointerdown', down, true)
    window.addEventListener('keydown', key, true)
    return () => {
      window.removeEventListener('pointerdown', down, true)
      window.removeEventListener('keydown', key, true)
    }
  }, [])
  return useCallback((e) => {
    const t = e.target
    if (pointer.current || !(t instanceof Element) || !t.matches(TEXT_FIELD)) return
    requestAnimationFrame(() => {
      if (document.activeElement !== t) return
      const box = t.parentElement
      const field = t.labels?.[0]?.parentElement
      if (!box) return
      const cs = getComputedStyle(document.scrollingElement || document.documentElement)
      const room = window.innerHeight - (parseFloat(cs.scrollPaddingTop) || 0) - (parseFloat(cs.scrollPaddingBottom) || 0)
      const whole = field && field.contains(box) && field.getBoundingClientRect().height <= room ? field : box
      // 'nearest' does nothing when it is in view already, and keeps to the scroll padding.
      whole.scrollIntoView({ block: 'nearest', inline: 'nearest' })
    })
  }, [])
}
