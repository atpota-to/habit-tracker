// Does You's rail fit beside Settings? (desktop only; You.jsx)
//
// Spec 4.2's two columns are Settings (flex 999 1 560px) and a rail of the
// level card and badges (340px, --inspector-w), a column gap apart. When the
// window is too narrow for both, a rail that simply wrapped would land under
// the whole Settings list, below the fold, though on a phone the level and
// badges come first. So You asks this hook, and when the rail doesn't fit it
// renders them above Settings instead: in the DOM as well as on screen, so
// Tab follows what you see.
//
// It measures the layout row itself (its content box, the gap and the rail
// width read from its computed style, so the CSS stays the one source of
// the sizes), before paint and again on every resize. Moving the rail never
// changes the row's own width, so the answer can't flip back and forth.
import { useLayoutEffect, useRef, useState } from 'react'

/** Settings' flex-basis in You.module.css (spec 4.2's main column). */
export const YOU_MAIN_MIN = 560
const RAIL_FALLBACK = 340

function railFits(el) {
  const cs = getComputedStyle(el)
  const inner = el.clientWidth - (parseFloat(cs.paddingLeft) || 0) - (parseFloat(cs.paddingRight) || 0)
  const gap = parseFloat(cs.columnGap) || 0
  const rail = parseFloat(cs.getPropertyValue('--inspector-w')) || RAIL_FALLBACK
  return inner >= YOU_MAIN_MIN + gap + rail
}

/**
 * @param {boolean} enabled  false on a phone (one column; nothing to measure)
 * @returns {[import('react').RefObject<HTMLElement>, boolean]} the ref for the
 *   layout row, and whether the rail fits beside Settings (true until measured)
 */
export function useYouRail(enabled = true) {
  const ref = useRef(null)
  const [fits, setFits] = useState(true)
  useLayoutEffect(() => {
    const el = ref.current
    if (!enabled || !el) return undefined
    const check = () => setFits(railFits(el))
    check()
    if (typeof ResizeObserver === 'function') {
      const ro = new ResizeObserver(check)
      ro.observe(el)
      return () => ro.disconnect()
    }
    window.addEventListener('resize', check)
    return () => window.removeEventListener('resize', check)
  }, [enabled])
  return [ref, fits]
}
