// A toast pushed away with a touch (app/effects/Toaster.jsx#useSwipeAway):
// when a touch on a toast stops being a press and is a drag, where the toast
// is drawn while a finger has it, and whether letting go sends it away. Pure
// over numbers, so scripts/check-shell.mjs asserts it in plain Node.
//
// A touch is a drag once it has travelled a little, and what is let go after
// a drag is never a click on the control under it. A finger pressing a
// button is not still, though: it rolls, and the point the screen reports
// moves with it. So a touch that went down on a control (the toast's action,
// its close button) stays a press for twice as far as one on its words,
// which has nothing to press. At one distance for both, a press on Open
// that travelled 8px was taken for a drag: the toast settled back and the
// press was lost (found 2027-01-01 with the harness's touch events, while
// looking into an Open that did nothing on an iPhone; that one was the
// build's fault, Toaster.jsx#keepFocus, and not this).

/** px a touch that went down on the toast's words travels before it is a drag. */
export const SWIPE_SLOP = 8
/** px for one that went down on a control: a press for longer. */
export const PRESS_SLOP = 16
/** px past which letting go sends the toast away. */
export const SWIPE_AWAY = 48
/** px/ms: a quick flick sends it away from FLICK_FROM. */
export const FLICK = 0.4
/** px a flick has to have gone. */
export const FLICK_FROM = 16
/** How much of a finger's move the toast follows away from its edge (up at the foot, down at the top). */
export const RESIST = 0.2

/**
 * The axis a touch has begun to drag the toast along ('x' | 'y'), or null
 * while it is still a press. `dx` and `dy` are from where it went down;
 * `onControl`: it went down on a control.
 */
export function dragAxis(dx, dy, onControl = false) {
  if (Math.hypot(dx, dy) < (onControl ? PRESS_SLOP : SWIPE_SLOP)) return null
  return Math.abs(dx) > Math.abs(dy) ? 'x' : 'y'
}

/**
 * Where a dragged toast is drawn, `{ dx, dy }` from its place. It moves
 * along its axis only; up or down it follows toward its edge (`top`: it
 * sits in the top half of the window) and resists the other way.
 */
export function dragOffset(axis, dx, dy, top = false) {
  if (axis === 'x') return { dx, dy: 0 }
  const out = top ? Math.min(0, dy) : Math.max(0, dy)
  return { dx: 0, dy: out || dy * RESIST }
}

/** How far a dragged toast has gone the way it leaves, px (negative: against its edge). */
export function dragFar(axis, offset, top = false) {
  if (axis === 'x') return Math.abs(offset.dx)
  return top ? -offset.dy : offset.dy
}

/**
 * Does letting go send the toast away? Past SWIPE_AWAY, or a quick flick
 * from FLICK_FROM; short of that it settles back. `ms` is how long the
 * touch lasted.
 */
export function sendsAway(axis, offset, top, ms) {
  const far = dragFar(axis, offset, top)
  return far > SWIPE_AWAY || (far > FLICK_FROM && far / Math.max(1, ms) > FLICK)
}
