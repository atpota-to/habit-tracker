import { useLayoutEffect, useMemo, useRef, useSyncExternalStore } from 'react'
import BackLink from './mt/BackLink.jsx'
import { useDesktop } from './mt/useDesktop.js'
import { useChrome } from '../hooks/useChrome.js'
import { useClosePage } from '../hooks/useClosePage.js'

/**
 * PageFrame — a page that used to be a sheet (docs/multitrack.md §C.3).
 *
 *   <PageFrame title="Notifications" back="You" right={<button …>Mark all read</button>}
 *              foot={<><Btn variant="text">Keep it</Btn><Btn>Delete Run</Btn></>}>
 *     …body…
 *   </PageFrame>
 *
 * The shell renders the chrome once (§C.1) and a screen DECLARES what goes
 * in it. This does that declaration for the pieces a sheet used to draw
 * itself, and puts them where the thumb is:
 *
 *  - PHONE. The bar carries the caps title only. Everything you press is in
 *    the dock, in as few rows as it needs. The usual page — a foot, no step
 *    words, no bar words — gets ONE row, the PAGE BAR: the way out (`‹ back`,
 *    or the `left` word, a Cancel) at the left, the foot's text secondary,
 *    and its ink primary at the right, all in the 72px action row. A page
 *    with step words (`zoom`) or bar words (`right`: Edit, Mark all read,
 *    Keep awake · Focus) gets two: the foot in the action row, and under it
 *    the PAGE ROW — the way out at the left, the step words dead centre, the
 *    page's words at the right. A page with no foot gets the page row alone.
 *    A dim reading beside a primary is dropped from the bar: it only ever
 *    truncated there.
 *  - DESKTOP. There is no dock: the bar carries `‹ back`, the title, the step
 *    words in its centre and the page's words at its right; the foot lands in
 *    the desk foot beside the nav words.
 *
 * The body is simply the page: it scrolls with the document, the keyboard
 * lifts the dock, and Back (the row's word, the system button, the edge
 * swipe) unwinds it. `tabs={false}` hides the tab row while you are inside a
 * flow; `flush` drops the page gutter for a Log or a timeline body; `insp`
 * asks for the desktop `1fr | 320px` grid; `narrow` (on unless `insp`) keeps
 * a sheet's measure on desktop; on a phone a short page sits against the
 * dock, where the thumb is, instead of hanging from the bar over empty paper
 * (`align="bottom"`, the default) — a page that must read from its head (a
 * solo, a league, and every `flush` page, which is a table) says or gets
 * `align="top"`.
 *
 * STABLE BY CONSTRUCTION. Declaring chrome re-renders the shell, which
 * re-renders the page under it, which would hand this component fresh nodes
 * and re-declare the chrome — a loop. So the spec registered with the shell
 * holds SLOT elements that never change identity, and the nodes flow to
 * them through a tiny store this frame owns: a prop change re-renders the
 * one slot in the bar, never the shell, never the page.
 *
 * @param {import('react').ReactNode} [title]   caps title, a NOUN
 * @param {string} [back='Back']                 the back word (what you return to)
 * @param {import('react').ReactNode} [left]     replaces the back word (a Cancel word)
 * @param {import('react').ReactNode} [right]    the page's words
 * @param {import('react').ReactNode} [foot]     the action row
 * @param {import('react').ReactNode} [zoom]     the step words
 * @param {boolean} [tabs=true]                  keep the tab row
 * @param {boolean} [flush]                      no page gutter
 * @param {boolean} [insp]                       the desktop inspector grid
 * @param {boolean} [narrow=!insp]               a reading column on desktop
 * @param {'top'|'bottom'} [align]               where a short page sits on a phone
 *                                               (default: top when flush, else bottom)
 * @param {boolean} [clockStrip=true]
 * @param {Function} [onClose]                   what the back word does (default: useClosePage)
 */
export default function PageFrame({
  title,
  back = 'Back',
  left,
  right,
  foot,
  zoom,
  tabs = true,
  flush = false,
  insp = false,
  narrow,
  align,
  clockStrip = true,
  onClose,
  children,
}) {
  const fallbackClose = useClosePage('/')
  const close = onClose || fallbackClose
  const desktop = useDesktop()

  const store = useRef(null)
  if (!store.current) store.current = makeSlots({})
  // After every commit the slots take the current nodes. useLayoutEffect, so
  // the bar never paints a frame behind the page.
  // Presence, not identity: the dock reserves rows for the slots it is given,
  // so a row appears or goes only when the page gains or loses it. On a phone
  // there is always a way out: in the page bar when the foot can share a row
  // with it, else in a page row of its own.
  const hasFoot = !!foot
  const hasZoom = !!zoom
  const hasRight = right != null && right !== false
  const hasTitle = title != null && title !== false
  const bar = !desktop && hasFoot && !hasZoom && !hasRight

  useLayoutEffect(() => {
    const way = left === undefined ? <BackLink onClick={close}>{back}</BackLink> : left
    store.current.set({
      title: title ?? null,
      left: desktop ? way : null,
      right: desktop ? (right ?? null) : null,
      centre: desktop ? (zoom ?? null) : null,
      act: foot ? bar ? <PageBar way={way}>{foot}</PageBar> : <div className="mt-pagefoot">{foot}</div> : null,
      zoom: desktop || bar ? null : <PageRow left={way} centre={zoom ?? null} right={right ?? null} />,
    })
  })

  const isNarrow = narrow ?? !insp
  // A flush page is a table or a board and reads from its head; anything
  // else short sits against the dock.
  const alignMode = align ?? (flush ? 'top' : 'bottom')
  const page =
    [flush && 'flush', insp && 'insp', isNarrow && 'narrow', alignMode === 'bottom' && 'bottom'].filter(Boolean).join(' ') ||
    null
  const spec = useMemo(
    () => ({
      left: desktop ? <Slot store={store.current} name="left" /> : null,
      title: hasTitle ? <Slot store={store.current} name="title" /> : null,
      right: desktop && hasRight ? <Slot store={store.current} name="right" /> : null,
      centre: desktop && hasZoom ? <Slot store={store.current} name="centre" /> : null,
      act: hasFoot ? <Slot store={store.current} name="act" /> : null,
      zoom: desktop || bar ? null : <Slot store={store.current} name="zoom" />,
      tabs,
      page,
      clockStrip,
    }),
    [desktop, bar, hasTitle, hasRight, hasFoot, hasZoom, tabs, page, clockStrip],
  )
  useChrome(spec)

  return <>{children}</>
}

/**
 * PageRow — a page's row in the dock (phone): the way out at the left, the
 * step words dead centre, the page's words at the right (03-chrome.css
 * `.mt-pagerow`). Screens that declare their own chrome (a profile, the
 * app settings, the landing's way in) build the same row with it.
 */
export function PageRow({ left, centre, right }) {
  return (
    <div className="mt-pagerow">
      <span className="mt-pagerow-l mt-pageway">{left}</span>
      <span className="mt-pagerow-c">{centre}</span>
      <span className="mt-pagerow-r">{right}</span>
    </div>
  )
}

/**
 * PageBar — a page's ONE row in the dock (phone), when its foot needs no row
 * of its own: the way out at the left, then the foot's own children (a text
 * secondary, the ink primary at the right). 03-chrome.css `.mt-pagefoot--bar`
 * drops a dim reading here — it only ever truncated.
 */
export function PageBar({ way, children }) {
  return (
    <div className="mt-pagefoot mt-pagefoot--bar">
      <span className="mt-pageway">{way}</span>
      {children}
    </div>
  )
}

/* ---- the slot store -------------------------------------------------------- */

function makeSlots(initial) {
  let value = initial
  const subs = new Set()
  return {
    get: () => value,
    set(next) {
      value = next
      subs.forEach((f) => f())
    },
    subscribe(f) {
      subs.add(f)
      return () => subs.delete(f)
    },
  }
}

function Slot({ store, name }) {
  const v = useSyncExternalStore(store.subscribe, store.get, store.get)
  return v[name] ?? null
}
