// Scroll edges (spec §5 "Scroll edges", §8): what part of the content is
// out of view, measured, so the edge it hides behind can fade and say there
// is more. Nothing is guessed: a box at its end, or a page whose content
// stops above its bar, shows no fade.
//
//   useScrollEdges(axis = 'y')   a box that scrolls itself (a sheet's body,
//       the inspector, a row that scrolls sideways). Returns a callback ref:
//       the box gets data-scroll-edges="y" (or "x"), and data-more-start or
//       data-more-end while part of it is out of view at that edge; base.css
//       fades that edge with a mask, so it fades into whatever is behind.
//   watchScrollEdges(box, axis)  the same for a box a component already
//       holds in a ref of its own (Ledger); returns the function that stops.
//   useFootOver(min)             a bar stuck to the bottom of the page (a
//       flow's foot, a sticky Save; ScrollFoot draws it). Returns
//       [ref, { over, much }]: the page's content runs on under the bar, and
//       by more than `min` px.
//   watchContentOver(fade, onChange)  <main>'s content runs on past the
//       bottom of `fade`, the line it hides behind (TabBar's fade sits on
//       the bar, or on the running clock over it); returns the function
//       that stops.
//   scrollerOf(el)               what scrolls `el` into view: its nearest
//       scrolling ancestor, else the document.
//
// Each one measures on scroll (any box, captured), on resize and when a box
// changes size, at most once a frame, and writes only when the answer
// changes, so a page that scrolls does not re-render.
import { useCallback, useRef, useState } from 'react'
import useIsoLayoutEffect from './useIsoLayoutEffect.js'

const canObserve = () => typeof ResizeObserver === 'function'

// Calls `fn` at most once a frame, however often it is asked.
function framed(fn) {
  let frame = 0
  const run = () => {
    frame = 0
    fn()
  }
  const queue = () => {
    if (!frame) frame = requestAnimationFrame(run)
  }
  queue.cancel = () => {
    if (frame) cancelAnimationFrame(frame)
    frame = 0
  }
  return queue
}

function setFlag(el, name, on) {
  if (on) {
    if (!el.hasAttribute(name)) el.setAttribute(name, '')
  } else if (el.hasAttribute(name)) el.removeAttribute(name)
}

export function watchScrollEdges(box, axis = 'y') {
  if (!box) return () => {}
  const x = axis === 'x'
  box.setAttribute('data-scroll-edges', x ? 'x' : 'y')
  const measure = () => {
    // Sideways in a right-to-left page counts down from 0.
    const pos = Math.abs(x ? box.scrollLeft : box.scrollTop)
    const room = x ? box.scrollWidth - box.clientWidth : box.scrollHeight - box.clientHeight
    setFlag(box, 'data-more-start', pos > 1)
    setFlag(box, 'data-more-end', room - pos > 1)
  }
  const queue = framed(measure)
  measure()
  box.addEventListener('scroll', queue, { passive: true })
  // The box and each thing in it: content that grows changes what is hidden
  // without changing the box.
  const sizes = canObserve() ? new ResizeObserver(queue) : null
  const observe = () => {
    if (!sizes) return
    sizes.disconnect()
    sizes.observe(box)
    for (const kid of box.children) sizes.observe(kid)
  }
  observe()
  const kids =
    typeof MutationObserver === 'function'
      ? new MutationObserver(() => {
          observe()
          queue()
        })
      : null
  kids?.observe(box, { childList: true })
  return () => {
    queue.cancel()
    box.removeEventListener('scroll', queue)
    sizes?.disconnect()
    kids?.disconnect()
    box.removeAttribute('data-scroll-edges')
    box.removeAttribute('data-more-start')
    box.removeAttribute('data-more-end')
  }
}

export function useScrollEdges(axis = 'y') {
  const stop = useRef(null)
  return useCallback(
    (box) => {
      stop.current?.()
      stop.current = box ? watchScrollEdges(box, axis) : null
    },
    [axis],
  )
}

// The element laid out just before `el`, skipping what takes no place in
// the flow (hidden, display: contents, absolutely placed, the visually
// hidden words).
function flowBefore(el) {
  for (let n = el.previousElementSibling; n; n = n.previousElementSibling) {
    if (!n.getClientRects().length) continue
    const pos = getComputedStyle(n).position
    if (pos === 'absolute' || pos === 'fixed') continue
    return n
  }
  return null
}

// How far the content before a stuck foot runs on under its top edge (its
// content box: bottom padding is no content): 0 or less while the foot sits
// in its place after it.
function hiddenUnder(foot) {
  const before = flowBefore(foot)
  if (!before) return 0
  const pad = parseFloat(getComputedStyle(before).paddingBottom) || 0
  return before.getBoundingClientRect().bottom - pad - foot.getBoundingClientRect().top
}

function watchWhile(el, measure, also = []) {
  const queue = framed(measure)
  measure()
  window.addEventListener('scroll', queue, { passive: true, capture: true })
  window.addEventListener('resize', queue)
  const sizes = canObserve() ? new ResizeObserver(queue) : null
  for (const box of [el, ...also]) if (box) sizes?.observe(box)
  return () => {
    queue.cancel()
    window.removeEventListener('scroll', queue, { capture: true })
    window.removeEventListener('resize', queue)
    sizes?.disconnect()
  }
}

const NOT_OVER = { over: false, much: false }

export function useFootOver(min = 16) {
  const ref = useRef(null)
  const [state, setState] = useState(NOT_OVER)
  useIsoLayoutEffect(() => {
    const foot = ref.current
    if (!foot) return undefined
    return watchWhile(
      foot,
      () => {
        const hidden = hiddenUnder(foot)
        const over = hidden > 1
        const much = hidden > min
        setState((s) => (s.over === over && s.much === much ? s : { over, much }))
      },
      // The foot's parent grows with the content before it.
      [foot.parentElement],
    )
  }, [min])
  return [ref, state]
}

// The bottom of what <main> holds (its content box), or null with no main.
function contentBottom() {
  const main = document.getElementById('main')
  if (!main) return null
  const pad = parseFloat(getComputedStyle(main).paddingBottom) || 0
  return main.getBoundingClientRect().bottom - pad
}

export function watchContentOver(fade, onChange) {
  if (!fade) return () => {}
  let last = null
  return watchWhile(
    fade,
    () => {
      const bottom = contentBottom()
      const line = fade.getBoundingClientRect().bottom
      const over = bottom != null && bottom - line > 1
      if (over !== last) {
        last = over
        onChange(over)
      }
    },
    // The page grows and shrinks with what each screen draws.
    [document.body],
  )
}

export function scrollerOf(el) {
  for (let n = el?.parentElement; n && n !== document.body; n = n.parentElement) {
    if (/(auto|scroll)/.test(getComputedStyle(n).overflowY) && n.scrollHeight > n.clientHeight) return n
  }
  return document.scrollingElement || document.documentElement
}
