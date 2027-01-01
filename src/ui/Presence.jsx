import { useCallback, useEffect, useRef, useState } from 'react'
import { presentRows, settleRow } from '../utils/listPresence.js'
import useIsoLayoutEffect from './useIsoLayoutEffect.js'
import s from './Presence.module.css'

/**
 * Presence: a row that arrives in a list, or leaves it, in view (spec §3.5).
 * One that leaves fades as its place closes up, the rows under it moving up
 * with it; one that arrives among rows already shown, or comes back (an
 * Undo), has its place open for it. 240ms (`--dur-sheet`); under reduced
 * motion the row only fades (120ms) and the list closes at once. Never on a
 * first draw, and never for rows added after the last one shown (an older
 * page): utils/listPresence.js has the rules.
 *
 *   const shown = usePresence(cards, { keyOf: (c) => c.id, partsOf: (c) => c.items.map((i) => i.uri), ready: feed.settled })
 *   <ul role="list" className={s.feed}>
 *     {shown.rows.map((r) => (
 *       <Presence as="li" key={r.id} phase={r.phase} onDone={() => shown.done(r.key)}>
 *         <FriendCard card={r.item} />
 *       </Presence>
 *     ))}
 *   </ul>
 *
 * usePresence(items, opts) → `{ rows, done }`
 *   items     the list as it is now
 *   keyOf     a row's key
 *   partsOf   what a row is made of (strings), so one re-keyed over the same
 *             things is the same row: it doesn't move, and keeps its `id`
 *   ready     false until the list has loaded: what is there then is a first draw
 *   rows      what to draw, `{ key, id, item, phase }`: a row that left is
 *             among them, with the item it had, until `done(key)`. Draw each
 *             under its `id` (React's key), which a re-keyed row keeps, so
 *             what it holds is updated rather than made again
 *   So draw the list while `rows.length`, not while `items.length`: the last
 *   row closes up before an empty state takes the list's place.
 *
 * Presence props
 *   as        the row's element ("div"; "li" in a list)
 *   phase     'in' | 'entering' | 'leaving'
 *   onDone    the row has finished moving
 *   className the row's
 *
 * A list that spaces its rows with `gap` says how much as `--presence-gap`
 * on itself, so the gap closes with the row.
 *
 * Accessibility: a row that is leaving is `inert` (out of the Tab order and
 * of the accessibility tree: what it showed is gone). If focus was in it, or
 * on a control of its that went with what it showed, focus moves to the
 * first link or button of the row after it (else the one before), without
 * scrolling, rather than falling to <body>.
 */
export default function Presence({ as: Tag = 'div', phase = 'in', onDone, className, children, ...rest }) {
  const ref = useRef(null)
  const done = useRef(onDone)
  done.current = onDone
  const moving = phase === 'entering' || phase === 'leaving'

  // An animation that never ends (a hidden tab, a browser that doesn't run it) still lets go.
  useEffect(() => {
    if (!moving) return undefined
    const t = setTimeout(() => done.current?.(), LONGEST)
    return () => clearTimeout(t)
  }, [phase, moving])

  // `inert` is set on the node, not as a prop: React 18 passes "" through and
  // React 19 reads "" as false.
  useIsoLayoutEffect(() => {
    const node = ref.current
    if (!node) return
    if (phase === 'leaving') handFocusOn(node)
    node.toggleAttribute('inert', phase === 'leaving')
  }, [phase])

  const onEnd = (e) => {
    if (moving && e.target === e.currentTarget) onDone?.()
  }
  return (
    <Tag
      {...rest}
      ref={ref}
      className={[s.row, className].filter(Boolean).join(' ')}
      data-phase={moving ? phase : undefined}
      onAnimationEnd={onEnd}
      onFocus={noteFocus}
      onBlur={noteBlur}
    >
      <div className={s.inner}>{children}</div>
    </Tag>
  )
}

/** Longer than any row takes: the fallback when no animation says it ended. */
const LONGEST = 1200
const FOCUSABLE = 'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'

// The row focus was last in. A control removed with what it showed fires no
// blur, so focus is on <body> by the time its row is seen leaving: this says
// it was there.
let lastFocus = null
function noteFocus(e) {
  lastFocus = e.currentTarget
}
function noteBlur(e) {
  // Focus went somewhere else by itself: nothing to hand on.
  if (lastFocus === e.currentTarget && !e.currentTarget.contains(e.relatedTarget)) lastFocus = null
}

function handFocusOn(node) {
  if (!node || typeof document === 'undefined') return
  const at = document.activeElement
  const had = node.contains(at) || (lastFocus === node && (!at || at === document.body))
  if (lastFocus === node) lastFocus = null
  if (!had) return
  const step = (dir) => {
    let el = node[dir]
    // Not a row leaving in this same draw (its `inert` may not be set yet).
    while (el && el.dataset.phase === 'leaving') el = el[dir]
    return el
  }
  const to = step('nextElementSibling') || step('previousElementSibling')
  to?.querySelector(FOCUSABLE)?.focus({ preventScroll: true })
}

export function usePresence(items, { keyOf, partsOf = null, ready = true } = {}) {
  // The rows as last drawn, written once a render is on the page (never
  // during one: a render thrown away must not count as drawn).
  const held = useRef(null)
  const left = useRef(new Set())
  const [, redraw] = useState(0)
  const next = (items || []).map((item) => ({ key: keyOf(item), item }))
  const rows = presentRows(ready ? held.current : null, next, { partsOf, returning: left.current })
  useIsoLayoutEffect(() => {
    held.current = ready ? rows : null
    for (const r of rows) if (r.phase === 'leaving') left.current.add(r.key)
  })
  const done = useCallback((key) => {
    const after = held.current ? settleRow(held.current, key) : held.current
    if (after === held.current) return
    held.current = after
    redraw((n) => n + 1)
  }, [])
  return { rows, done }
}
