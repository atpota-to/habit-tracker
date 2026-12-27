// useKeyboardFill(layerRef, panelRef, fillRef, on): keeps a sheet's fill
// where the sheet's fixed layer ends while the on-screen keyboard is up, so
// the page never shows between the sheet and the keys (utils/keyboardFill.js
// says why nothing fixed can do it; Sheet.module.css draws the box).
//
// The fill is a sibling of the layer in the sheet's portal, not inside it: a
// child of a fixed layer is clipped with it. It is `position: absolute`, so
// it is page content in document coordinates, and this hook writes its `top`
// (and --fill-x, --fill-w, --fill-overlap for the sheet's own span) from
// three rects read in one frame, and its height (--fill-h): a screen, less
// whatever would take the page more than a screen past its own end.
//
// It is on, `data-on`, while the visual viewport is a keyboard's height
// short of the layout one, and from the moment a field in the sheet that
// opens the keyboard takes focus, so the page is covered before the keys
// have risen; until they are measured it stops at the page's own end, so it
// never changes the page iOS is about to reveal the field over. Off, it is
// display: none and adds nothing to the page.
//
// iOS only (-webkit-touch-callout, as the CSS): nowhere else is the page
// drawn past the layout viewport, so nothing else listens or measures.
//
// It measures when the viewport or the page moves, when focus moves in the
// sheet, when the sheet changes size and while it rises or sinks, then each
// frame for a moment after, since iOS reports a pan as it ends and the sheet
// is still on its way.
import useIsoLayoutEffect from './useIsoLayoutEffect.js'
import { fillBox, fillHeight, keyboardUp } from '../utils/keyboardFill.js'
import { opensKeyboard } from '../utils/mobileAutofocus.js'

const SETTLE_MS = 700

const drawsPastTheViewport = () =>
  typeof CSS !== 'undefined' && typeof CSS.supports === 'function' && CSS.supports('-webkit-touch-callout', 'none')

export default function useKeyboardFill(layerRef, panelRef, fillRef, on) {
  useIsoLayoutEffect(() => {
    if (!on || typeof window === 'undefined') return undefined
    const layer = layerRef.current
    const panel = panelRef.current
    const fill = fillRef.current
    const viewport = window.visualViewport
    if (!layer || !panel || !fill || !viewport || !drawsPastTheViewport()) return undefined

    let top = 0
    let pageEnd = 0
    let shown = false
    let frame = 0
    let until = 0
    const last = {}

    function show(up) {
      if (up === shown) return
      shown = up
      if (!up) return fill.removeAttribute('data-on')
      // Where the page ends without the fill, read while it is still off.
      pageEnd = document.documentElement.scrollHeight
      fill.setAttribute('data-on', '')
    }

    // A field in the sheet that opens the keyboard has focus: the keys are
    // on their way, or up and not measured yet.
    const expected = () => layer.contains(document.activeElement) && opensKeyboard(document.activeElement)

    function measure() {
      const layerRect = layer.getBoundingClientRect()
      const up = keyboardUp(layerRect.height, viewport)
      show(up || expected())
      // Not drawn: no keyboard, or this is the dialog a responsive sheet is
      // from 1000px.
      if (!shown || !fill.getClientRects().length) return
      const radius = parseFloat(getComputedStyle(panel).borderTopLeftRadius) || 0
      const box = fillBox(layerRect, panel.getBoundingClientRect(), fill.getBoundingClientRect(), radius)
      if (Math.abs(box.dy) >= 0.25) {
        top = Math.round((top + box.dy) * 100) / 100
        fill.style.top = `${top}px`
      }
      // `top` is a document coordinate: nothing between the fill and the
      // root is positioned, so its containing block is the page.
      const screen = Math.max(layerRect.height, window.screen?.height || 0)
      const next = {
        '--fill-x': box.x,
        '--fill-w': box.width,
        '--fill-overlap': box.overlap,
        // Past the page's end only once the keyboard is up.
        '--fill-h': fillHeight(top, pageEnd, screen, up ? screen : 0),
      }
      for (const name of Object.keys(next)) {
        const value = Math.round(next[name])
        if (value === last[name]) continue
        last[name] = value
        fill.style.setProperty(name, `${value}px`)
      }
    }

    function tick() {
      frame = 0
      measure()
      if (performance.now() < until) frame = requestAnimationFrame(tick)
    }

    // Now, before the next paint, then every frame until things have settled.
    function follow() {
      measure()
      until = performance.now() + SETTLE_MS
      if (!frame) frame = requestAnimationFrame(tick)
    }

    const passive = { passive: true }
    viewport.addEventListener('resize', follow)
    viewport.addEventListener('scroll', follow)
    window.addEventListener('scroll', follow, passive)
    window.addEventListener('resize', follow)
    layer.addEventListener('focusin', follow)
    layer.addEventListener('focusout', follow)
    panel.addEventListener('animationstart', follow)
    const sized = typeof ResizeObserver === 'function' ? new ResizeObserver(follow) : null
    sized?.observe(panel)
    follow()

    return () => {
      if (frame) cancelAnimationFrame(frame)
      viewport.removeEventListener('resize', follow)
      viewport.removeEventListener('scroll', follow)
      window.removeEventListener('scroll', follow, passive)
      window.removeEventListener('resize', follow)
      layer.removeEventListener('focusin', follow)
      layer.removeEventListener('focusout', follow)
      panel.removeEventListener('animationstart', follow)
      sized?.disconnect()
      fill.removeAttribute('data-on')
    }
  }, [on, layerRef, panelRef, fillRef])
}
