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
 * itself: the head becomes the top bar (`‹ back` word, the caps title, the
 * word at the right) and the foot becomes the dock's 72px action row — the
 * row under the thumb, where a sheet's foot was — with a text secondary at
 * the left and the ink primary at the right. On desktop the same foot lands
 * in the desk foot. The body is simply the page: it scrolls with the
 * document, the keyboard lifts the dock, and Back (the bar's word, the
 * system button, the edge swipe) unwinds it.
 *
 * `zoom` fills the dock's 40px word row (the wizard's step words) — on desktop
 * there is no dock and the same words sit in the bar's centre, as the zoom
 * words do on Tracks; `tabs={false}` hides the tab row while you are inside a
 * flow; `flush` drops the
 * page gutter for a Log or a timeline body; `insp` asks for the desktop
 * `1fr | 320px` grid (the body's second child is an `<Inspector>`). On
 * desktop the page keeps a sheet's measure (`narrow`, on unless `insp`): a
 * run of rows across the whole width is not a form.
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
 * @param {import('react').ReactNode} [right]    the bar's right slot
 * @param {import('react').ReactNode} [foot]     the dock's action row
 * @param {import('react').ReactNode} [zoom]     the dock's word row
 * @param {boolean} [tabs=true]                  keep the tab row
 * @param {boolean} [flush]                      no page gutter
 * @param {boolean} [insp]                       the desktop inspector grid
 * @param {boolean} [narrow=!insp]               a reading column on desktop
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
  useLayoutEffect(() => {
    store.current.set({
      title: title ?? null,
      left: left === undefined ? <BackLink onClick={close}>{back}</BackLink> : left,
      right: right ?? null,
      act: foot ? <div className="mt-pagefoot">{foot}</div> : null,
      zoom: zoom ?? null,
    })
  })

  // Presence, not identity: the dock reserves rows for the slots it is given,
  // so a row appears or goes only when the page gains or loses it.
  const hasFoot = !!foot
  const hasZoom = !!zoom
  const hasRight = right != null && right !== false
  const hasTitle = title != null && title !== false
  const isNarrow = narrow ?? !insp
  const page = [flush && 'flush', insp && 'insp', isNarrow && 'narrow'].filter(Boolean).join(' ') || null
  const spec = useMemo(
    () => ({
      left: <Slot store={store.current} name="left" />,
      title: hasTitle ? <Slot store={store.current} name="title" /> : null,
      right: hasRight ? <Slot store={store.current} name="right" /> : null,
      centre: hasZoom && desktop ? <Slot store={store.current} name="zoom" /> : null,
      act: hasFoot ? <Slot store={store.current} name="act" /> : null,
      zoom: hasZoom && !desktop ? <Slot store={store.current} name="zoom" /> : null,
      tabs,
      page,
      clockStrip,
    }),
    [hasTitle, hasRight, hasFoot, hasZoom, desktop, tabs, page, clockStrip],
  )
  useChrome(spec)

  return <>{children}</>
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
