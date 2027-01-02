// useTileDrag({ ids, enabled, onDrop }) → a ref for a board's grid whose tiles
// can be dragged into another order while `enabled` (D-79; spec §3.5, §10.91).
//
// A mouse lifts a tile once it has moved a few px with the button down; a
// finger or a pen has to hold for a moment first, so a swipe over the tiles
// still scrolls the page, and a press without a move is still a press. The
// tile held follows the pointer inside its own grid, the others slide out of
// its way, and the page scrolls by itself near the top and the foot of the
// window. Letting go calls `onDrop(from, to)`, which writes the order; Esc, or
// the system taking the pointer, puts the tile back.
//
//   ids      what identifies the tiles, in the order they are drawn: a list
//            that changes under a drag (a load) ends it
//   onDrop   (from, to) → a promise, settled once the new order is in the store
//
// Nothing is rendered while a tile is held: the grid's children are ordered by
// CSS `order` and moved by transforms, on the nodes themselves. A node that
// React moved would lose the pointer. The order stays in those styles until the
// store's own comes back in `ids`, and then goes. Where a tile would land is
// utils/tileDrag.js. Whoever uses this gives a way to move one without
// dragging too (WCAG 2.5.7): the board's is in TileSheet.jsx.
import { useEffect, useLayoutEffect, useRef } from 'react'
import { edgeScroll, nearestPlace, slotsFor } from '../utils/tileDrag.js'
import { movedTo } from '../utils/trackerOrder.js'
import { prefersReducedMotion } from '../utils/geom.js'
import { haptic } from '../utils/haptics.js'

/** How long a finger holds a tile to lift it. */
const HOLD_MS = 200
/** How far a mouse goes before it lifts one, and what a finger may drift while it holds. */
const SLOP = 6
/** How far over the top or the foot of its grid a tile can be taken. Never past a side: enlarged, and with its pencil, it would widen a phone's page. */
const SLACK = 10

const clamp = (n, lo, hi) => Math.max(lo, Math.min(hi, n))

// Milliseconds of a --dur-* token (the build writes 220ms as .22s), and the ease they go with.
function motion() {
  const css = getComputedStyle(document.documentElement)
  const time = css.getPropertyValue('--dur-card').trim()
  return { duration: (parseFloat(time) || 0) * (time.endsWith('ms') ? 1 : 1000), easing: css.getPropertyValue('--ease-out').trim() || 'ease-out' }
}

// Where a tile is drawn, part way through a slide or not.
function drawnAt(el) {
  const { transform } = getComputedStyle(el)
  const m = transform && transform !== 'none' ? new DOMMatrixReadOnly(transform) : null
  return { x: el.offsetLeft + (m ? m.m41 : 0), y: el.offsetTop + (m ? m.m42 : 0) }
}

// The one click that follows a drag is the drag's end, not a press.
function swallowClick() {
  const stop = (e) => {
    e.preventDefault()
    e.stopPropagation()
  }
  window.addEventListener('click', stop, { capture: true, once: true })
  setTimeout(() => window.removeEventListener('click', stop, { capture: true }), 350)
}

function tileDrag(grid, latest) {
  let held = null // the press, and the drag it turns into
  let waiting = null // the tiles whose new order the store hasn't said yet
  const slides = new Map()

  const setOrder = (tiles) => tiles.forEach((el, i) => (el.style.order = String(i)))
  const settle = () => {
    if (!waiting) return
    const { tiles, focus } = waiting
    waiting = null
    for (const el of tiles) el.style.order = ''
    // A node that moved in the page lost its focus.
    if (focus?.isConnected && document.activeElement === document.body) focus.focus({ preventScroll: true })
  }

  const reorder = (h, to) => {
    const was = h.tiles.filter((el) => el !== h.li).map((el) => [el, drawnAt(el)])
    h.to = to
    setOrder(movedTo(h.tiles, h.from, to))
    if (h.still) return
    for (const [el, at] of was) {
      slides.get(el)?.cancel()
      slides.delete(el)
      const dx = at.x - el.offsetLeft
      const dy = at.y - el.offsetTop
      if (Math.abs(dx) < 1 && Math.abs(dy) < 1) continue
      slides.set(el, el.animate([{ transform: `translate(${dx}px, ${dy}px)` }, { transform: 'none' }], h.motion))
    }
  }

  // The held tile under the pointer, and the place it would have.
  const follow = (h) => {
    const box = grid.getBoundingClientRect()
    const x = clamp(h.x - h.grabX - box.left, 0, box.width - h.w)
    const y = clamp(h.y - h.grabY - box.top, -SLACK, box.height - h.h + SLACK)
    const to = nearestPlace(h.slots, x + h.w / 2, y + h.h / 2, h.from)
    if (to !== h.to) {
      reorder(h, to)
      haptic('select')
    }
    h.li.style.transform = `translate(${x - (h.li.offsetLeft - grid.offsetLeft)}px, ${y - (h.li.offsetTop - grid.offsetTop)}px)`
  }

  // Near the top or the foot of what the page's bars leave free, the page goes
  // on under the tile: only the way it has been taken, and only while there is
  // more of its own grid that way.
  const scroll = (h, seconds) => {
    const root = getComputedStyle(document.documentElement)
    const top = parseFloat(root.scrollPaddingTop) || 0
    const bottom = window.innerHeight - (parseFloat(root.scrollPaddingBottom) || 0)
    const speed = edgeScroll(h.y, top, bottom)
    const box = grid.getBoundingClientRect()
    const more = speed > 0 ? box.bottom > bottom : box.top < top
    if (!speed || !more || Math.sign(speed) !== Math.sign(h.y - h.y0)) {
      h.owed = 0
      return
    }
    h.owed += speed * seconds
    const px = Math.trunc(h.owed)
    if (!px) return
    h.owed -= px
    window.scrollBy(0, px)
  }

  const frame = (t) => {
    const h = held
    if (!h?.lifted) return
    scroll(h, Math.min(50, t - (h.last ?? t)) / 1000)
    h.last = t
    follow(h)
    h.raf = requestAnimationFrame(frame)
  }

  const lift = () => {
    const h = held
    const box = h.li.getBoundingClientRect()
    const css = getComputedStyle(grid)
    const columns = css.gridTemplateColumns.split(' ').map(parseFloat)
    h.tiles = [...grid.children]
    h.from = h.tiles.indexOf(h.li)
    h.to = h.from
    // A tile is stretched to its row, so its own height is read unstretched.
    grid.style.alignItems = 'start'
    const tiles = h.tiles.map((el) => ({ span: Number(el.dataset.span) || 1, height: el.getBoundingClientRect().height }))
    grid.style.alignItems = ''
    h.slots = slotsFor({
      tiles,
      from: h.from,
      columns: columns.length,
      columnWidth: columns[0],
      gapX: parseFloat(css.columnGap) || 0,
      gapY: parseFloat(css.rowGap) || 0,
      dense: css.gridAutoFlow.includes('dense'),
    })
    Object.assign(h, { lifted: true, w: box.width, h: box.height, grabX: h.x0 - box.left, grabY: h.y0 - box.top, owed: 0, still: prefersReducedMotion(), motion: motion() })
    h.li.dataset.held = 'up'
    grid.dataset.dragging = ''
    if (!h.touch) h.li.setPointerCapture?.(h.id)
    haptic('medium')
    h.raf = requestAnimationFrame(frame)
  }

  // Back in the grid: from where it was let go of to its place.
  const land = (h) => {
    const { li } = h
    const from = li.style.transform
    li.style.transform = ''
    li.dataset.held = 'down'
    delete grid.dataset.dragging
    const down = () => {
      if (li.dataset.held === 'down') delete li.dataset.held
    }
    if (h.still || !from || h.now) down()
    else li.animate([{ transform: from }, { transform: 'none' }], h.motion).finished.then(down, down)
  }

  // `keep`: the tile stays where it was taken. `now`: with no motion, its list
  // having changed or gone.
  const letGo = (keep, now = false) => {
    const h = held
    if (!h) return
    held = null
    clearTimeout(h.timer)
    cancelAnimationFrame(h.raf)
    listen(false)
    if (!h.lifted) return
    if (h.moved && !now) swallowClick()
    if (now) {
      h.now = true
      for (const a of slides.values()) a.cancel()
    } else if (keep) follow(h)
    if (!keep && !now && h.to !== h.from) {
      const at = drawnAt(h.li)
      reorder(h, h.from)
      h.li.style.transform = `translate(${at.x - h.li.offsetLeft}px, ${at.y - h.li.offsetTop}px)`
    }
    land(h)
    if (!keep || h.to === h.from) {
      for (const el of h.tiles) el.style.order = ''
      return
    }
    const focus = grid.contains(document.activeElement) ? document.activeElement : null
    waiting = { tiles: h.tiles, focus }
    const mine = waiting
    const over = () => requestAnimationFrame(() => waiting === mine && settle())
    Promise.resolve(latest.current.onDrop(h.from, h.to)).then(over, over)
  }

  const onDown = (e) => {
    if (held || waiting || !e.isPrimary || e.button !== 0 || grid.children.length < 2) return
    let li = e.target
    while (li && li.parentElement !== grid) li = li.parentElement
    if (!li) return
    const touch = e.pointerType !== 'mouse'
    held = { id: e.pointerId, li, touch, x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY }
    if (touch) held.timer = setTimeout(lift, HOLD_MS)
    listen(true)
  }
  const onMove = (e) => {
    const h = held
    if (e.pointerId !== h?.id) return
    h.x = e.clientX
    h.y = e.clientY
    if (!h.moved && Math.hypot(h.x - h.x0, h.y - h.y0) > SLOP) {
      // A finger that goes before the tile is lifted is scrolling.
      if (h.touch && !h.lifted) return letGo(false)
      h.moved = true
      if (!h.lifted) lift()
    }
  }
  const onUp = (e) => e.pointerId === held?.id && letGo(!!held.moved)
  const onCancel = (e) => e.pointerId === held?.id && letGo(false)
  const onKey = (e) => {
    if (e.key !== 'Escape' || !held?.lifted) return
    e.preventDefault()
    e.stopPropagation()
    letGo(false)
  }
  const onBlur = () => letGo(false)
  const listen = (on) => {
    const set = on ? 'addEventListener' : 'removeEventListener'
    window[set]('pointermove', onMove)
    window[set]('pointerup', onUp)
    window[set]('pointercancel', onCancel)
    window[set]('blur', onBlur)
    window[set]('keydown', onKey, true)
  }

  // Once a tile is up its finger no longer scrolls. Safari asks for this from
  // the gesture's start, so it is heard all the while the tiles can be moved.
  const onTouchMove = (e) => {
    if (held?.lifted && e.cancelable) e.preventDefault()
  }
  const onMenu = (e) => {
    if (held?.touch) e.preventDefault()
  }
  const noDrag = (e) => e.preventDefault()
  grid.addEventListener('pointerdown', onDown)
  grid.addEventListener('touchmove', onTouchMove, { passive: false })
  grid.addEventListener('contextmenu', onMenu)
  grid.addEventListener('dragstart', noDrag)
  grid.dataset.movable = ''

  return {
    // Its list changed: what was just dropped is in the store, or another
    // change came under a tile still held, which goes back.
    changed() {
      letGo(false, true)
      settle()
    },
    stop() {
      letGo(false, true)
      settle()
      grid.removeEventListener('pointerdown', onDown)
      grid.removeEventListener('touchmove', onTouchMove)
      grid.removeEventListener('contextmenu', onMenu)
      grid.removeEventListener('dragstart', noDrag)
      delete grid.dataset.movable
    },
  }
}

export function useTileDrag({ ids, enabled, onDrop }) {
  const ref = useRef(null)
  const drag = useRef(null)
  const latest = useRef(null)
  latest.current = { onDrop }
  const order = ids.join(' ')
  useLayoutEffect(() => {
    drag.current?.changed()
  }, [order])
  useEffect(() => {
    if (!enabled || !ref.current) return undefined
    const mine = tileDrag(ref.current, latest)
    drag.current = mine
    return () => {
      drag.current = null
      mine.stop()
    }
  }, [enabled])
  return ref
}

export default useTileDrag
