import { useRef } from 'react'
import s from './DashedOutline.module.css'
import { DASH_WIDTH, dashesFor } from './dashes.js'
import useIsoLayoutEffect from './useIsoLayoutEffect.js'

// One observer for every outline on the page. It is told a box's size after
// the browser has laid it out and before it paints, so nothing here measures
// (a read that forces a layout) and no outline is seen with the wrong dashes.
let sizes = null
const observer = () =>
  (sizes ||= new ResizeObserver((entries) => {
    for (const { target, contentRect } of entries) {
      const rect = target.firstElementChild
      if (rect) rect.style.strokeDasharray = dashesFor(contentRect.width, contentRect.height, Number(target.dataset.r))
    }
  }))

/**
 * DashedOutline: the outline of something still to come (spec 2.3): today's
 * day box, tonight's bar, a rating not given yet, a cell of the ledger. Fine
 * dashes, a whole number of them round any box (dashes.js), the same in every
 * browser.
 *
 * It fills its parent, which is positioned, has no border of its own and sets
 * the line's colour as `--dashes`.
 *
 * - `radius`: the parent's corner in px (a circle's: half its side or more).
 */
export default function DashedOutline({ radius = 0 }) {
  const ref = useRef(null)
  const r = Math.max(0, radius - DASH_WIDTH / 2)
  useIsoLayoutEffect(() => {
    const el = ref.current
    if (!el || typeof ResizeObserver === 'undefined') return undefined
    const ro = observer()
    ro.observe(el)
    return () => ro.unobserve(el)
  }, [r])
  return (
    <svg ref={ref} className={s.outline} data-r={r} aria-hidden="true" focusable="false">
      <rect width="100%" height="100%" rx={r} />
    </svg>
  )
}
