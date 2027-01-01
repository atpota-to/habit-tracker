import { forwardRef, useEffect, useImperativeHandle, useRef, useState } from 'react'
import { Icons } from './icons.jsx'
import { scrollerOf, useFootOver } from './scrollEdges.js'
import s from './ScrollFoot.module.css'

/**
 * ScrollFoot: a bar that sticks to the bottom of the page (a flow's foot,
 * a sticky Save, a tracker's "5 km · Log a run") and says when the page runs
 * on under it (spec §5 "Scroll edges"). While content is hidden under it, a
 * fade rises from its top edge in its own background, so the content
 * dissolves into the bar instead of being cut by it. With `hint`, an arrow
 * also grows out of the bar's top edge when a lot is hidden and the page
 * hasn't been scrolled: a tab in the bar's own background, inside the band
 * the fade takes, so it never covers a control further up. It bobs twice,
 * goes at the first scroll, and a press scrolls the page on. A fade alone
 * says nothing when the fold lands in a gap between two sections, so a page
 * whose own bar hides most of it (a tracker's, a challenge's) asks for the
 * arrow too.
 *
 *   <ScrollFoot className={s.foot} hint={step}>
 *     <Button full>Next</Button>
 *   </ScrollFoot>
 *
 * Props
 *   as         'div' (default), or any element
 *   hint       false (default); true, or a key that starts it afresh when it
 *              changes (a flow's step, a page's record): the arrow shows
 *              again on each
 *   className  the screen's own bar: it places the bar (sticky, bottom 0)
 *              and paints its background, which the fade takes
 *   ...rest    on the bar (data-*, aria-*)
 *
 * The bar must be positioned (sticky is); the fade and the arrow hang from
 * its top edge. Nothing shows while the bar sits in its place after the
 * content, nor while keyboard focus is on the page (base.css): the fade
 * would dim a focus ring the page's scroll padding keeps above the bar.
 *
 * Accessibility: the fade is drawn; the arrow is aria-hidden and out of the
 * tab order (a pointer's shortcut; a keyboard scrolls with focus, a screen
 * reader reads on). It takes no focus when pressed.
 */
const HINT_AFTER = 500 // ms the page stays still before the arrow shows
const HINT_MIN = 16 // px of content hidden under the bar before the arrow is worth it: more than a sliver

const ScrollFoot = forwardRef(function ScrollFoot({ as: Tag = 'div', hint = false, className, children, ...rest }, ref) {
  const [own, { over, much }] = useFootOver(HINT_MIN)
  useImperativeHandle(ref, () => own.current, [own])
  const hinting = hint !== false && hint != null
  const [shown, press] = useHint(own, hinting, hint, much)
  return (
    <Tag
      ref={own}
      className={[s.foot, className].filter(Boolean).join(' ')}
      data-scroll-foot=""
      data-over={over || undefined}
      {...rest}
    >
      {hinting && (
        <button
          type="button"
          className={s.hint}
          data-shown={shown || undefined}
          tabIndex={-1}
          aria-hidden="true"
          // A press scrolls; it never takes focus (it is about to go).
          onMouseDown={(e) => e.preventDefault()}
          onClick={press}
        >
          <span className={s.arrow}>
            <Icons.chevronDown size={20} />
          </span>
        </button>
      )}
      {children}
    </Tag>
  )
})

export default ScrollFoot

// The arrow: shown HINT_AFTER ms after a lot is first hidden, unless the
// page scrolls first; spent by the first scroll away from where it was (a
// page put back at its top doesn't spend it), until `key` changes.
function useHint(footRef, on, key, much) {
  const [shown, setShown] = useState(false)
  const spent = useRef(false)
  const last = useRef(key)
  if (last.current !== key) {
    last.current = key
    spent.current = false
  }
  useEffect(() => {
    if (!on || !much || spent.current || !footRef.current) {
      setShown(false)
      return undefined
    }
    const box = scrollerOf(footRef.current)
    const page = box === document.scrollingElement || box === document.documentElement
    const target = page ? window : box
    let at = box.scrollTop
    const onScroll = () => {
      const now = box.scrollTop
      if (now <= 4) at = now
      else if (Math.abs(now - at) > 4) {
        spent.current = true
        setShown(false)
      }
    }
    target.addEventListener('scroll', onScroll, { passive: true })
    const timer = setTimeout(() => {
      if (!spent.current) setShown(true)
    }, HINT_AFTER)
    return () => {
      clearTimeout(timer)
      target.removeEventListener('scroll', onScroll)
    }
  }, [on, much, key, footRef])

  const press = () => {
    spent.current = true
    setShown(false)
    const box = scrollerOf(footRef.current)
    const page = box === document.scrollingElement || box === document.documentElement
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    box.scrollBy({
      top: Math.round((page ? window.innerHeight : box.clientHeight) * 0.6),
      behavior: still ? 'auto' : 'smooth',
    })
  }
  return [shown, press]
}
