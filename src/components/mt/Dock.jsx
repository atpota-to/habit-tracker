import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { cx } from './cx.js'

/**
 * Dock — the bottom chrome (docs/multitrack.md §C.1; Week.dc.html).
 *
 *   .mt-dock                 sticky, opaque paper, 1px ink line on top
 *      .mt-dock-clock 44px   the running clock's strip (omitted when idle)
 *      .mt-dock-act   72px   the screen's action row   (omitted when empty)
 *      .mt-dock-zoom  40px   the screen's word row     (omitted when empty)
 *      .mt-dock-tabs  48px   the five tab words        (the `tabs` node)
 *
 * The clock row is the running-clock telltale on a phone (§C.1): the one
 * live thing off the timeline sits with the other things you press, at the
 * thumb, not under the top bar where the Stop word is out of reach.
 *
 * STICKY, NEVER FIXED. The document is the scroll region and `--scroll-buffer`
 * keeps iOS from re-anchoring it — see 00-base.css for the full mechanic.
 * The dock adds the home-indicator inset (`--safe-bottom`) as its own padding, so
 * `--dock-h` stays the sum of the ROWS and every page adds the safe area once.
 * A dock with no rows at all renders nothing — not even its line.
 *
 * HOW --dock-h IS SET. §C.1 says the dock sets it as an inline custom property
 * on `.mt-app`. A primitive must not climb the DOM to find an ancestor, so the
 * height is DERIVED from which rows were passed — a pure `calc()` of the row
 * tokens, exact by construction while every row is its token height — and
 * reported through `onHeight`. The shell writes it on `.mt-app` (and mirrors
 * it on the document root, so fixed overlays outside `.mt-app` — the toaster
 * — resolve the same value). One row may GROW: the action row is
 * `min-height`, because a solo's mechanic lives there on a phone and a clock's
 * category words sit over its transport (Solo-Time.dc.html). So the dock also
 * MEASURES its own rows (a ResizeObserver on itself, never on an ancestor)
 * and reports the measured sum once it has one; the derived value covers the
 * first frame. A Dock rendered without `onHeight` simply lays out; nothing
 * reserves for it.
 *
 * `act` and `zoom` arrive from the chrome store, so they change as you move
 * between screens and the reservation follows them.
 *
 * @param {import('react').ReactNode} [clock] the running clock's strip (a <ClockStrip/>)
 * @param {import('react').ReactNode} [act]   the 72px action row's contents
 * @param {import('react').ReactNode} [zoom]  the 40px word row's contents
 * @param {import('react').ReactNode} [tabs]  a <Tabs/> (renders .mt-dock-tabs)
 * @param {(h: string) => void} [onHeight]    called with a CSS length for --dock-h
 */
export default function Dock({ clock, act, zoom, tabs, onHeight, className, ...rest }) {
  const ref = useRef(null)
  const rows = []
  if (clock) rows.push('var(--tap)')
  if (act) rows.push('var(--act-h)')
  if (zoom) rows.push('var(--zoom-h)')
  if (tabs) rows.push('var(--tabs-h)')
  const derived = rows.length ? `calc(${rows.join(' + ')})` : '0px'
  const [measured, setMeasured] = useState(null)
  const hasClock = !!clock
  const hasAct = !!act
  const hasZoom = !!zoom
  const hasTabs = !!tabs

  useLayoutEffect(() => {
    const el = ref.current
    if (!el || typeof ResizeObserver === 'undefined') {
      setMeasured(null)
      return undefined
    }
    const measure = () => {
      const px = Array.from(el.children).reduce((s, c) => s + (c.offsetHeight || 0), 0)
      setMeasured(px > 0 ? `${Math.round(px)}px` : null)
    }
    measure()
    const ro = new ResizeObserver(measure)
    ro.observe(el)
    return () => ro.disconnect()
  }, [hasClock, hasAct, hasZoom, hasTabs])

  const height = rows.length ? measured || derived : '0px'
  useEffect(() => {
    if (onHeight) onHeight(height)
  }, [height, onHeight])

  if (!rows.length) return null

  return (
    <div ref={ref} className={cx('mt-dock', className)} {...rest}>
      {clock ? <div className="mt-dock-clock">{clock}</div> : null}
      {act ? <div className="mt-dock-act">{act}</div> : null}
      {zoom ? <div className="mt-dock-zoom">{zoom}</div> : null}
      {tabs}
    </div>
  )
}
