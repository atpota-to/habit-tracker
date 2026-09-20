import { useCallback, useEffect, useReducer, useRef, useState } from 'react'
import { haptic } from '../../utils/haptics.js'
import { clamp, snapToStep } from '../../utils/grain.js'
import { FINE_1, FINE_1_PX, FINE_2, FINE_2_PX, FLOAT_EDGE_PX, HAPTIC, INTENT_PX } from './constants.js'

/**
 * useScrub — the shared pointer-capture engine behind every drag mechanic in
 * Multitrack (Scrub, Tapper's typed path, a Lane that accepts a drag, the
 * ruler's window shift). Moved here VERBATIM from
 * `src/components/grain/useScrub.js`, which ported it from the working rig at
 * `docs/grain-rig.html`: its behaviour is normative (docs/multitrack.md §0.1
 * and §D), so do NOT reimplement pointer handling anywhere else.
 *
 * What it guarantees (all of it found by building the rig):
 *  - Pointer Events with `setPointerCapture`, and `pointercancel` / lost capture
 *    handled identically to `pointerup`.
 *  - A 4px (`INTENT_PX`) horizontal intent threshold, so a TAP never sets a
 *    value. `immediate: true` opts out (comb teeth and strata bars are meant to
 *    respond to a tap).
 *  - `preventDefault()` only AFTER the threshold is passed, so a vertical
 *    scroll gesture starting on the row is never swallowed. Pair with
 *    `touch-action: pan-y` from `.mt-scrub` / `.mt-tapper` / a lane.
 *  - Fine mode: drag AWAY from the row vertically → ×1/4 past 44px, ×1/12 past
 *    110px, re-anchoring whenever the tier changes so there is no jump.
 *  - Haptics on drag recognition, every step crossing, and commit — routed
 *    through `utils/haptics.js`, which honours the user's setting.
 *  - Keyboard: ←/→ (and ↓/↑) ±1 step, Shift ±`bigStep`, Home/End.
 *
 * PERFORMANCE — read this before wiring one up. `onPaint(value, meta)` is
 * called synchronously on every pointermove; write straight to DOM refs there
 * (fill width, float position, value text). React state must NOT be set per
 * move. `dragging` is the only state this hook owns and it flips exactly twice
 * per gesture. Consumers that genuinely want a render per step crossing (Comb,
 * Strata — a handful of zones) pass `reactive: true` or simply setState inside
 * their own `onChange`.
 *
 * @param {object}   o
 * @param {number}   o.min      scaled-integer minimum
 * @param {number}   o.max      scaled-integer maximum
 * @param {number}   o.step     scaled-integer step
 * @param {number}   o.value    current value (the caller stays the source of truth)
 * @param {Function} [o.onChange] (next) — fires per step crossing while dragging
 * @param {Function} [o.onCommit] (next) — fires once on release / keyboard change
 * @param {boolean}  [o.fine]     enable the away-drag multipliers
 * @param {boolean}  [o.disabled]
 * @param {Function} [o.onPaint]  (value, meta) — synchronous; paint DOM here
 * @param {boolean}  [o.zones]    map x onto N equal zones instead of a ramp
 * @param {boolean}  [o.immediate] act on pointerdown (skip the intent threshold)
 * @param {boolean}  [o.reactive] re-render on every step crossing
 * @param {number}   [o.bigStep]  Shift+arrow multiplier (default 10)
 * @returns {{ ref, dragging, live, floatLeft, factor, bind, get, set }}
 */
export function useScrub({
  min = 0,
  max = 100,
  step = 1,
  value = 0,
  onChange,
  onCommit,
  fine = false,
  disabled = false,
  onPaint,
  zones = false,
  immediate = false,
  reactive = false,
  bigStep = 10,
} = {}) {
  const ref = useRef(null)
  const [dragging, setDragging] = useState(false)
  const [, bump] = useReducer((n) => n + 1, 0)

  // Latest props, read by handlers that outlive the render that made them.
  const p = useRef(null)
  p.current = { min, max, step, value, onChange, onCommit, fine, disabled, onPaint, zones, immediate, reactive, bigStep }

  // Transient gesture state. Never triggers a render.
  const g = useRef({
    // The step grid constrains what a DRAG produces; it must never rewrite a
    // value the caller already holds. Anchoring on the raw value is what keeps
    // the control agreeing with the record it edits.
    cur: value,
    active: false,
    moved: false,
    rect: null,
    downX: 0,
    last: null,
    fineFrom: null,
    floatLeft: 0,
    factor: 1,
    pointerId: null,
  })

  // While idle the caller owns the value; adopt prop changes so the next
  // gesture starts from the truth. A drag in flight always wins.
  useEffect(() => {
    if (g.current.active) return
    g.current.cur = value
  }, [value])

  // The native move/up/cancel listeners are attached on pointerdown and torn
  // down on release, so a mounted-but-idle row costs nothing. `detach` is kept
  // in a ref so unmount cleanup is stable.
  const detachRef = useRef(null)
  const detach = useCallback(() => {
    const d = detachRef.current
    detachRef.current = null
    if (d) d()
  }, [])

  const apply = useCallback((ev) => {
    const P = p.current
    const G = g.current
    const rect = G.rect
    if (!rect) return
    const w = rect.width || 1
    const x = ev.clientX - rect.left
    const dy = Math.abs(ev.clientY - (rect.top + rect.height / 2))
    const span = P.max - P.min

    // Fine mode — sensitivity drops as the finger leaves the row. Re-anchor on
    // every tier change so the value doesn't leap when you cross the boundary.
    let factor = 1
    if (P.fine && dy > FINE_1_PX) {
      factor = dy > FINE_2_PX ? FINE_2 : FINE_1
      if (!G.fineFrom || G.fineFrom.factor !== factor) G.fineFrom = { x, value: G.cur, factor }
    } else {
      G.fineFrom = null
    }

    let raw
    if (G.fineFrom) {
      const perPx = (span / w) * G.fineFrom.factor
      raw = G.fineFrom.value + (x - G.fineFrom.x) * perPx
    } else if (P.zones) {
      // N equal zones — a tooth/bar is as wide as its share of the row.
      const n = Math.max(1, Math.round(span / (P.step || 1)) + 1)
      const idx = clamp(Math.floor((x / w) * n), 0, n - 1)
      raw = P.min + idx * (P.step || 1)
    } else {
      raw = P.min + (x / w) * span
    }

    const next = snapToStep(raw, P.step, P.min, P.max)
    const changed = next !== G.cur
    if (changed) {
      G.cur = next
      if (G.last !== null && next !== G.last) haptic(HAPTIC.step)
      G.last = next
      if (P.onChange) P.onChange(next)
    }

    G.factor = factor
    // 46px keeps the widest bubble (value + multiplier) inside the row.
    G.floatLeft = clamp(x, FLOAT_EDGE_PX, Math.max(FLOAT_EDGE_PX, rect.width - FLOAT_EDGE_PX))
    if (P.onPaint) {
      P.onPaint(G.cur, { dragging: true, moved: G.moved, floatLeft: G.floatLeft, factor, x })
    }
    if (P.reactive && changed) bump()
  }, [])

  const end = useCallback(() => {
    const P = p.current
    const G = g.current
    if (!G.active) return
    G.active = false
    detach()
    const el = ref.current
    if (el && G.pointerId != null) {
      try {
        if (el.hasPointerCapture?.(G.pointerId)) el.releasePointerCapture(G.pointerId)
      } catch {
        /* the pointer is already gone — nothing to release */
      }
    }
    G.pointerId = null
    const moved = G.moved
    G.moved = false
    G.fineFrom = null
    G.factor = 1
    if (P.onPaint) {
      P.onPaint(G.cur, { dragging: false, moved, floatLeft: G.floatLeft, factor: 1 })
    }
    setDragging(false)
    if (moved) {
      haptic(HAPTIC.commit)
      if (P.onCommit) P.onCommit(G.cur)
    }
  }, [detach])

  const move = useCallback((ev) => {
    const G = g.current
    if (!G.active) return
    if (!G.moved) {
      // A tap must not set a value — wait for real horizontal intent.
      if (Math.abs(ev.clientX - G.downX) < INTENT_PX) return
      G.moved = true
      setDragging(true)
      haptic(HAPTIC.dragStart)
    }
    apply(ev)
    // Only now, so a vertical scroll that started here still belongs to the page.
    ev.preventDefault()
  }, [apply])

  const onPointerDown = useCallback((ev) => {
    const P = p.current
    const G = g.current
    if (P.disabled) return
    if (ev.pointerType === 'mouse' && ev.button !== 0) return
    const el = ref.current
    if (!el) return

    G.rect = el.getBoundingClientRect()
    G.active = true
    G.moved = false
    G.fineFrom = null
    G.last = G.cur
    G.downX = ev.clientX
    G.pointerId = ev.pointerId
    try {
      el.setPointerCapture(ev.pointerId)
    } catch {
      /* capture is best-effort; the listeners below still fire */
    }

    const onMove = (e) => move(e)
    const onEnd = () => end()
    el.addEventListener('pointermove', onMove, { passive: false })
    el.addEventListener('pointerup', onEnd)
    el.addEventListener('pointercancel', onEnd)
    el.addEventListener('lostpointercapture', onEnd)
    detachRef.current = () => {
      el.removeEventListener('pointermove', onMove)
      el.removeEventListener('pointerup', onEnd)
      el.removeEventListener('pointercancel', onEnd)
      el.removeEventListener('lostpointercapture', onEnd)
    }

    if (P.immediate) {
      G.moved = true
      setDragging(true)
      haptic(HAPTIC.dragStart)
      apply(ev)
    }
  }, [apply, end, move])

  const onKeyDown = useCallback((ev) => {
    const P = p.current
    const G = g.current
    if (P.disabled) return
    const s = (P.step || 1) * (ev.shiftKey ? P.bigStep : 1)
    let raw = null
    if (ev.key === 'ArrowRight' || ev.key === 'ArrowUp') raw = G.cur + s
    else if (ev.key === 'ArrowLeft' || ev.key === 'ArrowDown') raw = G.cur - s
    else if (ev.key === 'Home') raw = P.min
    else if (ev.key === 'End') raw = P.max
    if (raw === null) return
    ev.preventDefault()
    const next = snapToStep(raw, P.step, P.min, P.max)
    if (next === G.cur) return
    G.cur = next
    G.last = next
    haptic(HAPTIC.step)
    if (P.onChange) P.onChange(next)
    if (P.onPaint) P.onPaint(next, { dragging: false, moved: false, floatLeft: G.floatLeft, factor: 1 })
    if (P.onCommit) P.onCommit(next)
    bump()
  }, [])

  // Never leave a listener (or a captured pointer) behind.
  useEffect(() => () => {
    const d = detachRef.current
    detachRef.current = null
    if (d) d()
    g.current.active = false
  }, [])

  /** The value under the finger right now (safe to read inside a handler). */
  const get = useCallback(() => g.current.cur, [])

  /** Force the engine's idea of the value — used when a Strata pick rewinds a row. */
  const set = useCallback((v) => {
    const P = p.current
    const next = snapToStep(v, P.step, P.min, P.max)
    g.current.cur = next
    g.current.last = next
    if (P.onPaint) P.onPaint(next, { dragging: false, moved: false, floatLeft: g.current.floatLeft, factor: 1 })
    return next
  }, [])

  return {
    ref,
    dragging,
    live: dragging ? g.current.cur : value,
    floatLeft: g.current.floatLeft,
    factor: g.current.factor,
    bind: { ref, onPointerDown, onKeyDown },
    get,
    set,
  }
}

export default useScrub
