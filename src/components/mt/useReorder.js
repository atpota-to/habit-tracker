import { useCallback, useEffect, useRef, useState } from 'react'
import { haptic } from '../../utils/haptics.js'
import { prefersReducedMotion } from '../../utils/geom.js'
import { INTENT_PX } from './constants.js'

/**
 * useReorder — the pointer engine behind Reorder, the fifth mechanic: press a
 * row and drag it up or down the run to move it (docs/multitrack.md §D,
 * §C.4 "Reorder"). The one VERTICAL gesture in the app; every horizontal
 * drag is useScrub's, and this hook keeps the same guarantees that engine
 * found by building the rig:
 *
 *  - Pointer Events with `setPointerCapture`; `pointercancel` and lost
 *    capture end the gesture exactly like `pointerup`.
 *  - A 4px (`INTENT_PX`) vertical intent threshold, so a tap on a row in
 *    reorder mode never moves it, and `preventDefault()` only after that —
 *    the row carries `touch-action: none` while the mode is on
 *    (12-mechanics.css), so the page does not pan under the drag.
 *  - Haptics on lift, on every slot crossed, and on the drop — through
 *    `utils/haptics.js`, which honours the user's setting.
 *  - A keyboard path on every row: ↑/↓ move it one slot, Home/End to the
 *    ends. Escape while dragging puts it back.
 *
 * PERFORMANCE: nothing here sets React state per move. The lifted row and
 * its neighbours are painted with `transform: translateY()` straight on the
 * DOM; `dragging` is the only state and flips twice per gesture. The order
 * itself is the caller's: `onMove(from, to)` fires ONCE on the drop (or on a
 * key), the caller reorders its array, React re-keys the rows, and the
 * transforms are gone before that render lands. Key rows by identity, never
 * by index, so focus and the open editor follow the row that moved.
 *
 * Geometry is measured once at lift, in PAGE coordinates (rect + scrollY),
 * so the page may scroll under the drag: near the top or bottom edge of the
 * viewport the window scrolls a little on every move, and the target slot
 * is worked out from where the lifted row's centre now is against the
 * midpoints of the others.
 *
 * @param {object}   o
 * @param {boolean}  o.active   the reorder mode is on (rows are handles)
 * @param {number}   o.count    how many rows
 * @param {Function} o.onMove   (from, to) — the caller reorders its list
 * @param {boolean}  [o.disabled]
 * @returns {{ listRef, rowProps, dragging }}
 */
export function useReorder({ active = false, count = 0, onMove, disabled = false } = {}) {
  const listRef = useRef(null)
  const [dragging, setDragging] = useState(false)

  const p = useRef(null)
  p.current = { active, count, onMove, disabled }

  const g = useRef({
    on: false,
    moved: false,
    pointerId: null,
    el: null,
    rows: [],
    rects: [],
    from: -1,
    to: -1,
    downY: 0,
  })

  const detachRef = useRef(null)
  const detach = useCallback(() => {
    const d = detachRef.current
    detachRef.current = null
    if (d) d()
  }, [])

  const rowsOf = useCallback(() => {
    const list = listRef.current
    if (!list) return []
    return Array.from(list.querySelectorAll(':scope > [data-reorder="row"], :scope > * > [data-reorder="row"]'))
  }, [])

  const clearPaint = useCallback(() => {
    const G = g.current
    for (const r of G.rows) {
      r.style.transform = ''
      r.classList.remove('mt-reorder-lift')
    }
    listRef.current?.classList.remove('mt-reorder--drag')
  }, [])

  const paint = useCallback((dy) => {
    const G = g.current
    const { from, rects, rows } = G
    const h = rects[from]?.height || 0
    const centre = rects[from].top + h / 2 + dy
    // The slot: how many OTHER rows sit above the lifted row's centre.
    let to = 0
    for (let j = 0; j < rects.length; j++) {
      if (j === from) continue
      if (rects[j].top + rects[j].height / 2 < centre) to++
    }
    if (to !== G.to) {
      if (G.to !== -1) haptic('select')
      G.to = to
    }
    for (let j = 0; j < rows.length; j++) {
      if (j === from) continue
      let shift = 0
      if (from < to && j > from && j <= to) shift = -h
      else if (to < from && j >= to && j < from) shift = h
      rows[j].style.transform = shift ? `translateY(${shift}px)` : ''
    }
    rows[from].style.transform = `translateY(${dy}px)`
  }, [])

  const end = useCallback((cancel = false) => {
    const G = g.current
    const P = p.current
    if (!G.on) return
    G.on = false
    detach()
    const el = G.el
    if (el && G.pointerId != null) {
      try {
        if (el.hasPointerCapture?.(G.pointerId)) el.releasePointerCapture(G.pointerId)
      } catch {
        /* the pointer is already gone */
      }
    }
    G.pointerId = null
    const moved = G.moved
    const { from, to } = G
    G.moved = false
    clearPaint()
    setDragging(false)
    if (moved && !cancel && to !== -1 && to !== from) {
      haptic('heavy')
      if (P.onMove) P.onMove(from, to)
    }
    G.rows = []
    G.rects = []
    G.from = -1
    G.to = -1
  }, [clearPaint, detach])

  const move = useCallback((ev) => {
    const G = g.current
    if (!G.on) return
    const pageY = ev.clientY + window.scrollY
    const dy = pageY - G.downY
    if (!G.moved) {
      // A tap in reorder mode is still a tap: wait for real vertical intent.
      if (Math.abs(dy) < INTENT_PX) return
      G.moved = true
      G.rows[G.from]?.classList.add('mt-reorder-lift')
      listRef.current?.classList.add('mt-reorder--drag')
      setDragging(true)
      haptic('medium')
    }
    ev.preventDefault()
    // Keep the drag alive past the viewport's edges.
    const edge = 56
    if (ev.clientY < edge) window.scrollBy(0, -8)
    else if (ev.clientY > window.innerHeight - edge) window.scrollBy(0, 8)
    paint(dy)
  }, [paint])

  const onPointerDown = useCallback((ev, index) => {
    const P = p.current
    const G = g.current
    if (!P.active || P.disabled) return
    if (ev.pointerType === 'mouse' && ev.button !== 0) return
    const rows = rowsOf()
    const el = rows[index]
    if (!el) return

    G.rows = rows
    G.rects = rows.map((r) => {
      const b = r.getBoundingClientRect()
      return { top: b.top + window.scrollY, height: b.height }
    })
    G.from = index
    G.to = -1
    G.on = true
    G.moved = false
    G.el = el
    G.downY = ev.clientY + window.scrollY
    G.pointerId = ev.pointerId
    try {
      el.setPointerCapture(ev.pointerId)
    } catch {
      /* capture is best-effort; the listeners below still fire */
    }

    const onMove = (e) => move(e)
    const onEnd = () => end(false)
    const onKey = (e) => {
      if (e.key === 'Escape') end(true)
    }
    el.addEventListener('pointermove', onMove, { passive: false })
    el.addEventListener('pointerup', onEnd)
    el.addEventListener('pointercancel', onEnd)
    el.addEventListener('lostpointercapture', onEnd)
    window.addEventListener('keydown', onKey)
    detachRef.current = () => {
      el.removeEventListener('pointermove', onMove)
      el.removeEventListener('pointerup', onEnd)
      el.removeEventListener('pointercancel', onEnd)
      el.removeEventListener('lostpointercapture', onEnd)
      window.removeEventListener('keydown', onKey)
    }
  }, [end, move, rowsOf])

  const onKeyDown = useCallback((ev, index) => {
    const P = p.current
    if (!P.active || P.disabled) return
    let to = null
    if (ev.key === 'ArrowUp') to = index - 1
    else if (ev.key === 'ArrowDown') to = index + 1
    else if (ev.key === 'Home') to = 0
    else if (ev.key === 'End') to = P.count - 1
    if (to === null) return
    ev.preventDefault()
    if (to < 0 || to >= P.count || to === index) return
    haptic('select')
    if (P.onMove) P.onMove(index, to)
  }, [])

  // Never leave a listener (or a captured pointer) behind.
  useEffect(() => () => {
    const d = detachRef.current
    detachRef.current = null
    if (d) d()
    g.current.on = false
  }, [])

  // Leaving the mode mid-gesture drops the row where it was.
  useEffect(() => {
    if (!active) end(true)
  }, [active, end])

  /**
   * The props a row takes: identity for the engine, the handlers, and the
   * accessible name. Spread them on the row element and key it by identity.
   */
  const rowProps = useCallback(
    (index, name = 'this row') => {
      const P = p.current
      if (!P.active || P.disabled) return {}
      return {
        'data-reorder': 'row',
        tabIndex: 0,
        role: 'button',
        'aria-roledescription': 'sortable',
        'aria-label': `${name}, ${index + 1} of ${P.count}. Drag it, or press an arrow key, to move it.`,
        onPointerDown: (ev) => onPointerDown(ev, index),
        onKeyDown: (ev) => onKeyDown(ev, index),
      }
    },
    [onKeyDown, onPointerDown]
  )

  return { listRef, rowProps, dragging, reduced: prefersReducedMotion() }
}

export default useReorder
