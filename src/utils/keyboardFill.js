// What is drawn under a phone sheet while the on-screen keyboard is up
// (ui/useKeyboardFill.js, ui/Sheet.module.css "Under the keyboard").
//
// iOS never resizes the layout viewport for the keyboard: it shrinks the
// visual one and pans it, and when a sheet's field has focus the pan ends
// with the layout viewport's bottom edge, the sheet's, level with the top of
// what the keyboard covers. From iOS 26 that cover is glass (the keyboard,
// its bar, Safari's address pill), and WebKit clips every fixed layer to the
// layout viewport (RenderLayerCompositor::viewportConstrainedSublayers:
// ClippingAndAnchor where the content inset fill is on), while the page
// itself is drawn on under the glass. So the page shows below the sheet,
// undimmed, and nothing fixed can cover it: a sheet that bleeds past its own
// layer is cut at the same edge.
//
// The fill is page content instead: a box in document coordinates, kept
// where the fixed layer ends. These are its rules, pure over numbers and
// rects, so scripts/check-shell.mjs asserts them in plain Node.

// The visual viewport shorter than the layout one by less than this is a
// browser toolbar, or iOS 26's viewport left a few px out after a keyboard
// (WebKit 297779), not a keyboard.
export const KEYBOARD_MIN = 100

// How far the sheet's colour reaches up behind the sheet, so a frame in which
// the page has moved and the box hasn't followed yet shows no seam.
export const FILL_OVERLAP = 64

const clamp = (n, lo, hi) => Math.min(hi, Math.max(lo, n))

/**
 * Is the on-screen keyboard up? `layoutHeight` is the layout viewport's (a
 * fixed, inset: 0 layer's own height), `viewport` the visualViewport's
 * `{ height, scale }`. A pinch only magnifies: its height is read at scale 1.
 */
export function keyboardUp(layoutHeight, viewport) {
  if (!viewport || !(layoutHeight > 0) || !(viewport.height > 0)) return false
  const scale = viewport.scale > 0 ? viewport.scale : 1
  return layoutHeight - viewport.height * scale > KEYBOARD_MIN
}

/**
 * Where the fill goes, from three rects read in the same frame, all in
 * client coordinates: `layer` (the fixed layer), `panel` (the sheet as it is
 * drawn now, mid-rise included) and `fill` (the box where it is). `radius`
 * is the sheet's top corner.
 *
 *   dy       move the box's top by this: it starts where the layer ends
 *   x, width the sheet's own span inside the box, for the sheet's colour
 *   overlap  how far that colour reaches up behind the sheet: never past the
 *            sheet's square part, so none while the sheet is still below
 *
 * Measured against the box itself, not a scroll offset, so it holds whatever
 * the browser calls scrollY while the visual viewport is panned.
 */
export function fillBox(layer, panel, fill, radius = 0) {
  return {
    dy: layer.bottom - fill.top,
    x: panel.left - fill.left,
    width: panel.width,
    overlap: clamp(layer.bottom - (panel.top + radius), 0, FILL_OVERLAP),
  }
}

/**
 * How tall the fill is. `top` is where it starts and `pageEnd` where the
 * page ended before the fill was on, both in document coordinates; `screen`
 * is the screen's height, more than any keyboard and its glass; `past` is
 * how far beyond the page's own end it may run.
 *
 * A screen tall, cut where it would run more than `past` beyond the end.
 * The fill is page content, so past the end it makes the page longer, and
 * it follows the layout viewport: with no cap, a page dragged behind the
 * sheet would scroll on for ever, the fill making room for itself. `past`
 * is a screen while the keyboard is up, and 0 while it is only expected (a
 * field has focus, the keys aren't measured yet): then the fill hides what
 * the page has below the sheet and adds nothing to its length, so iOS
 * reveals the field over the page it knew.
 */
export function fillHeight(top, pageEnd, screen, past = screen) {
  if (!(screen > 0)) return 0
  return clamp(pageEnd + clamp(past, 0, screen) - top, 0, screen)
}
