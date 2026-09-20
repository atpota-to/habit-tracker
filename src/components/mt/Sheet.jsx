import { useEffect, useId, useRef, useState } from 'react'
import { DISMISS_OFFSET, DISMISS_VELOCITY } from './constants.js'
import { cx } from './cx.js'

// ---- shared, ref-counted page state ---------------------------------------
// Two sheets can be mounted at once (a detail over a list), so the body lock
// and the keyboard inset are counted rather than toggled.

let locks = 0
let prevOverflow = ''

function lockBody() {
  if (locks === 0) {
    prevOverflow = document.body.style.overflow
    // BODY ONLY, never <html>: locking the root flips iOS into the short
    // layout-viewport regime and shoves the sticky dock.
    document.body.style.overflow = 'hidden'
  }
  locks += 1
}
function unlockBody(self) {
  locks = Math.max(0, locks - 1)
  if (locks > 0) return
  // Another modal may still be up that this ref count knows nothing about —
  // during the transition that is an unconverted sheet from the old system.
  // Do not unlock the page out from under it. `self` is this sheet's own
  // panel, which is still in the DOM for the length of its exit transition.
  const open = document.querySelectorAll('[role="dialog"][aria-modal="true"]')
  for (const el of open) if (el !== self) return
  document.body.style.overflow = prevOverflow
}

let kbCount = 0
let kbOff = null

function measureKeyboard() {
  const vv = window.visualViewport
  if (!vv) return
  const inset = Math.max(0, window.innerHeight - vv.height - vv.offsetTop)
  // Under 120px it is a browser toolbar, not a keyboard.
  document.documentElement.style.setProperty('--kb', inset > 120 ? `${Math.round(inset)}px` : '0px')
}
function watchKeyboard() {
  kbCount += 1
  if (kbCount > 1 || typeof window === 'undefined' || !window.visualViewport) return
  const vv = window.visualViewport
  const on = () => measureKeyboard()
  vv.addEventListener('resize', on)
  vv.addEventListener('scroll', on)
  kbOff = () => {
    vv.removeEventListener('resize', on)
    vv.removeEventListener('scroll', on)
  }
  measureKeyboard()
}
function unwatchKeyboard() {
  kbCount = Math.max(0, kbCount - 1)
  if (kbCount > 0) return
  if (kbOff) kbOff()
  kbOff = null
  document.documentElement.style.removeProperty('--kb')
}

/**
 * Sheet — the panel every flow opens in.
 *
 *   <Sheet open={open} onClose={close} title="Goal · Run"
 *          left={<button className="mt-s mt-dim" onClick={close}>Cancel</button>}
 *          right={<button className="mt-s" onClick={save}>Save</button>}
 *          foot={<><Btn variant="text">Remove the goal</Btn><Btn onClick={save}>Save goal</Btn></>}>
 *     …rows…
 *   </Sheet>
 *
 * grab line → head (44px: a word left · the caps title centre · a word right)
 * → body (scrolls) → foot (64px sticky: one text secondary at the left, one
 * ink primary at the right, at the thumb). It is PAPER, separated from the
 * page by the scrim and a 1px ink line — never a second surface colour, never
 * a shadow (docs/multitrack.md §C.3).
 *
 * Slides up on a phone; on desktop it is a --sheet-w right-side panel that
 * fades, as it does under reduced motion.
 *
 * WHAT IT GUARANTEES (§L, preserved from GRAIN):
 *  - Focus moves into the panel on open (after a tick, so an autoFocus input
 *    inside wins) and back to whatever had it on close.
 *  - `aria-modal` + `aria-labelledby` the title.
 *  - A ref-counted scroll lock on document.body ONLY.
 *  - The `--kb` keyboard inset from visualViewport, so the foot stays above
 *    the keyboard instead of under it.
 *  - Drag the grab line down to dismiss (120px, or a flick past 700px/s).
 *
 * ESCAPE is the shell's: `Layout`'s shared backdrop owns Escape-to-close for
 * every sheet at once, so this component does not bind it. A Sheet used
 * outside the shell draws its own scrim (`scrim`); pass `scrim={false}` when
 * the shell already has one up.
 *
 * @param {boolean} open @param {Function} onClose
 * @param {import('react').ReactNode} [title]  caps text for the head's centre
 * @param {import('react').ReactNode} [left] @param {import('react').ReactNode} [right]
 * @param {import('react').ReactNode} [foot]
 * @param {string} [labelledBy]   id of an existing title node, when the head is custom
 * @param {boolean} [scrim=true]
 * @param {boolean} [flush=false] the body drops its gutter (a timeline, a ledger)
 * @param {*} [scrollResetKey]    the body scrolls back to the top whenever this
 *   changes — a multi-step sheet (the wizard, a solo swapping to its settings)
 *   passes its step, so step 2 does not open half-way down step 1.
 */
export default function Sheet({
  open = false,
  onClose,
  title,
  left,
  right,
  foot,
  labelledBy,
  scrim = true,
  flush = false,
  scrollResetKey,
  className,
  children,
  ...rest
}) {
  const autoId = useId()
  const titleId = labelledBy || `${autoId}-t`
  const panelRef = useRef(null)
  const bodyRef = useRef(null)
  const returnRef = useRef(null)
  const drag = useRef(null)

  const [mounted, setMounted] = useState(open)
  const [shown, setShown] = useState(false)

  // Mount, then flip the class on the next frame so the transition runs;
  // unmount only once it has finished going out.
  useEffect(() => {
    if (open) {
      setMounted(true)
      const id = requestAnimationFrame(() => setShown(true))
      return () => cancelAnimationFrame(id)
    }
    setShown(false)
    const id = setTimeout(() => setMounted(false), 320)
    return () => clearTimeout(id)
  }, [open])

  // Focus in on open, back out on close.
  useEffect(() => {
    if (!open) return undefined
    returnRef.current = document.activeElement
    const id = setTimeout(() => {
      const el = panelRef.current
      if (el && !el.contains(document.activeElement)) el.focus()
    }, 0)
    return () => {
      clearTimeout(id)
      const back = returnRef.current
      returnRef.current = null
      if (back && typeof back.focus === 'function' && document.contains(back)) back.focus()
    }
  }, [open])

  // A view swap inside one sheet starts at the top of the new view.
  useEffect(() => {
    if (!open) return
    if (bodyRef.current) bodyRef.current.scrollTop = 0
  }, [open, scrollResetKey])

  // Page state while it is up.
  useEffect(() => {
    if (!open) return undefined
    lockBody()
    watchKeyboard()
    return () => {
      // Read the ref AT CLEANUP, not when the effect ran: this effect fires on
      // the render where `open` flipped true, one commit before the panel is
      // in the tree. At cleanup the panel is still mounted (it has its exit
      // transition to finish), so this is the live node — and null once the
      // whole sheet unmounts, which is exactly what unlockBody wants.
      unlockBody(panelRef.current)
      unwatchKeyboard()
    }
  }, [open])

  if (!mounted) return null

  // ---- drag the grab line down to dismiss ----
  const onGrabDown = (ev) => {
    const el = panelRef.current
    if (!el) return
    drag.current = { y: ev.clientY, t: performance.now(), id: ev.pointerId }
    try {
      ev.currentTarget.setPointerCapture(ev.pointerId)
    } catch {
      /* best effort */
    }
  }
  const onGrabMove = (ev) => {
    const d = drag.current
    const el = panelRef.current
    if (!d || !el) return
    const dy = Math.max(0, ev.clientY - d.y)
    el.style.transition = 'none'
    el.style.transform = `translateY(${dy}px)`
  }
  const onGrabUp = (ev) => {
    const d = drag.current
    const el = panelRef.current
    drag.current = null
    if (!d || !el) return
    const dy = Math.max(0, ev.clientY - d.y)
    const dt = Math.max(1, performance.now() - d.t)
    el.style.transition = ''
    el.style.transform = ''
    if ((dy > DISMISS_OFFSET || (dy / dt) * 1000 > DISMISS_VELOCITY) && onClose) onClose()
  }

  return (
    <>
      {scrim ? (
        <div
          className={cx('mt-sheet-scrim', shown && 'mt-sheet-scrim--open')}
          onClick={onClose}
          aria-hidden="true"
        />
      ) : null}
      <div
        {...rest}
        ref={panelRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby={title || labelledBy ? titleId : undefined}
        tabIndex={-1}
        className={cx('mt-sheet', shown && 'mt-sheet--open', flush && 'mt-sheet--flush', className)}
      >
        <div
          className="mt-sheet-grab"
          aria-hidden="true"
          onPointerDown={onGrabDown}
          onPointerMove={onGrabMove}
          onPointerUp={onGrabUp}
          onPointerCancel={onGrabUp}
        />
        {left || title || right ? (
          <div className="mt-sheet-head">
            <span>{left}</span>
            {title ? (
              <h2 id={titleId} className="mt-caps--l mt-ink">
                {title}
              </h2>
            ) : (
              <span />
            )}
            <span>{right}</span>
          </div>
        ) : null}
        <div ref={bodyRef} className="mt-sheet-body">
          {children}
        </div>
        {foot ? <div className="mt-sheet-foot">{foot}</div> : null}
      </div>
    </>
  )
}
