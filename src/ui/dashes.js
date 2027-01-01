// The dashes of a "still to come" outline (ui/DashedOutline.jsx).
//
// A CSS `dashed` border leaves the dash to the browser, and at 2px each of
// them draws one about 6px long, Safari with gaps as long: an 18 by 13 day box
// came out as four brackets. So the outline is an SVG rect whose dashes are
// counted here from the box it is drawn round.

/** The outline's weight, the longest one dash and its gap run to, and the dash's part of that. */
export const DASH_WIDTH = 1.5
export const DASH_PERIOD = 4.6
export const DASH_PART = 0.58

/** How far it is round a `w` by `h` box whose corners are `r` (a corner is never past half a side). */
export function roundBox(w, h, r = 0) {
  const c = Math.max(0, Math.min(r, w / 2, h / 2))
  return 2 * (w + h) - 8 * c + 2 * Math.PI * c
}

/**
 * The `stroke-dasharray` for that box: a whole number of dashes, so the last
 * one meets the first with the same gap as the others, each with its gap close to
 * DASH_PERIOD long. '' for a box with no size (not laid out yet).
 */
export function dashesFor(w, h, r = 0) {
  const round = roundBox(w, h, r)
  if (!(w > 0) || !(h > 0) || !Number.isFinite(round)) return ''
  const one = round / Math.max(4, Math.round(round / DASH_PERIOD))
  const dash = one * DASH_PART
  return `${dash.toFixed(3)} ${(one - dash).toFixed(3)}`
}
