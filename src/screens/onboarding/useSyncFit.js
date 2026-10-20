// Do the sync words fit in first run's phone top row, between the mark (or
// Back) and the count and Skip? (FirstRun.jsx)
//
// Spec 10.5 puts the sync words at the top right of a phone's header, and
// there they never push the title down. But first run's top row is short of
// room, and how much the words need changes with what they say ("Offline",
// "Offline · 3 changes to sync", "Can’t reach the server") and with the
// step (the mark, or Back), so CSS alone can't tell when they no longer
// fit. This measures: while they fit they sit in the row; when they don't,
// on a line of their own under it, so they are never cut short. They keep
// one place in the tree either way (moving them would mount SyncStatus
// again and lose what it was about to announce); the CSS moves them.
//
// It reads the row's content box, its column gap and the width of each of
// its three parts (the words at their natural width: FirstRun.module.css
// draws them at max-content), before paint, on every render and whenever
// the row or the words' slot change size. Moving the words never changes the
// row's width or the other parts', so the answer can't flip back and forth.
import { useLayoutEffect, useRef, useState } from 'react'

function wordsFit(row) {
  const slot = row.querySelector('[data-fit="sync"]')
  // The words themselves (SyncStatus's chip; none while all is synced), not
  // their slot, which takes an inset under the row.
  const words = slot?.querySelector('[data-sync]')
  if (!words) return true
  const w = (el) => el.getBoundingClientRect().width
  const cs = getComputedStyle(row)
  const inner = row.clientWidth - (parseFloat(cs.paddingLeft) || 0) - (parseFloat(cs.paddingRight) || 0)
  const gap = parseFloat(cs.columnGap) || 0
  const parts = [...row.children]
  const need = parts.reduce((sum, el) => sum + (el === slot ? w(words) : w(el)), 0) + gap * (parts.length - 1)
  return need <= inner + 0.5
}

/**
 * @param {boolean} enabled  false on desktop (the words have their own line there)
 * @returns {[import('react').RefObject<HTMLElement>, boolean]} the ref for the
 *   top row, and whether the words go under it (false until measured)
 */
export function useSyncFit(enabled = true) {
  const ref = useRef(null)
  const [below, setBelow] = useState(false)

  // Every render: the step may have swapped the mark for Back.
  useLayoutEffect(() => {
    const row = ref.current
    if (enabled && row) setBelow(!wordsFit(row))
  })

  useLayoutEffect(() => {
    const row = ref.current
    if (!enabled || !row || typeof ResizeObserver !== 'function') return undefined
    const ro = new ResizeObserver(() => setBelow(!wordsFit(row)))
    ro.observe(row)
    const words = row.querySelector('[data-fit="sync"]')
    if (words) ro.observe(words)
    return () => ro.disconnect()
  }, [enabled])

  return [ref, enabled && below]
}

export default useSyncFit
