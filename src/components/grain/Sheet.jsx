import { useEffect, useId, useRef } from 'react'
import { AnimatePresence, motion, useDragControls } from 'motion/react'
import { X } from 'lucide-react'
import { cx, prefersReducedMotion } from '../../utils/grain.js'
import { isTouchDevice } from '../../utils/device.js'
import { isTextEntry } from '../../utils/mobileAutofocus.js'
import { DISMISS_OFFSET, DISMISS_VELOCITY, DUR_SHEET, EASE_OUT } from './constants.js'

// Body-scroll lock shared across all open sheets. Without it, touch-scrolling a
// sheet whose body doesn't need to scroll chains through to the page behind it
// (the panel is a fixed overlay but the window is still the scroll root).
//
// Lock `body` ONLY — never the documentElement. <html> is the viewport scroller,
// and making it `overflow:hidden` flips iOS into its shorter, non-scrollable
// layout-viewport regime — the very thing the app's permanent `--scroll-buffer`
// overflow works around — which shoves the sticky dock up into the safe area the
// moment a sheet opens. Keeping <html> scrollable holds the regime steady.
//
// A ref count keeps stacked sheets (a sheet opening another) from unlocking early.
let _lockCount = 0
function lockBodyScroll() {
  if (typeof document === 'undefined') return
  if (_lockCount === 0) document.body.style.overflow = 'hidden'
  _lockCount++
}
function unlockBodyScroll() {
  if (typeof document === 'undefined') return
  _lockCount = Math.max(0, _lockCount - 1)
  if (_lockCount === 0) document.body.style.overflow = ''
}

/**
 * Sheet — the panel. Bottom sheet on a phone, centred modal from 720px up (CSS
 * decides). Paper, one hairline, radius 0: no glass, no blur, no shadow.
 *
 * The dim scrim is NOT drawn here — it is a single shared `.g-sheet-scrim`
 * layer owned by Layout, so swapping one sheet for another animates the
 * outgoing panel over the same backdrop instead of stacking two of them.
 *
 * Prop-compatible with the sheet it replaces, so its call sites are unchanged:
 * `{ open, onClose, title, header, headerActions, children, footer,
 *    scrollResetKey, size }`.
 *
 *   <Sheet open={open} onClose={close} title="Log water"
 *          footer={<Btn variant="primary" block onClick={save}>Save</Btn>}>
 *     …
 *   </Sheet>
 */
export default function Sheet({
  open,
  onClose,
  title,
  header,
  children,
  footer,
  scrollResetKey,
  headerActions,
  size = 'md',
}) {
  const dragControls = useDragControls()
  const panelRef = useRef(null)
  const bodyRef = useRef(null)
  const restoreRef = useRef(null)
  const titleId = useId()

  // Latch the last OPEN render's content so the close animation has something to
  // show: closing nulls the store state that drives the body in the very same
  // render that starts the exit, and without this the panel slides away empty.
  const latched = useRef({ title, header, children, footer, headerActions })
  if (open) latched.current = { title, header, children, footer, headerActions }
  const shown = open ? { title, header, children, footer, headerActions } : latched.current

  // Remember where focus was BEFORE the panel took it, so closing can hand it
  // back. This is read during render, not in the open-effect: by the time an
  // effect runs the panel is mounted and a field inside it may already hold
  // focus, and restoring to THAT on close re-focuses an input still on screen
  // mid-exit-animation (the latched content keeps it mounted) — on a phone that
  // pops the keyboard just as the sheet leaves, so the page jumps up and only
  // settles once the panel finally unmounts. On the opening render `panelRef` is
  // still null, so what we record is the opener. Anything inside the panel is
  // ignored, which makes this safe to re-run on every render while open.
  if (open && typeof document !== 'undefined') {
    const active = document.activeElement
    if (active && active !== document.body && !panelRef.current?.contains(active)) restoreRef.current = active
  }

  // Dialog focus management: move focus into the panel on open so keyboard and
  // screen-reader users are not left in the page behind it; restore it on close.
  useEffect(() => {
    if (open) {
      // After the mount tick, so an autoFocus input inside the sheet wins.
      const t = setTimeout(() => {
        const panel = panelRef.current
        if (panel && !panel.contains(document.activeElement)) panel.focus()
      }, 0)
      return () => clearTimeout(t)
    }
    const prev = restoreRef.current
    restoreRef.current = null
    if (!prev || typeof prev.focus !== 'function' || !document.contains(prev)) return undefined
    // Restoring focus is a keyboard-navigation courtesy. On touch it would open
    // the on-screen keyboard for a field the user never tapped, so text entry is
    // left alone there — buttons and the like still get their focus back.
    if (isTouchDevice() && isTextEntry(prev)) return undefined
    prev.focus()
    return undefined
  }, [open])

  useEffect(() => {
    if (!open) return undefined
    lockBodyScroll()
    return unlockBodyScroll
  }, [open])

  // Always show the top of the body on open, and whenever a wizard steps
  // (`scrollResetKey={step}`) — the scroller is one persistent node across steps.
  useEffect(() => {
    if (open && bodyRef.current) bodyRef.current.scrollTop = 0
  }, [open, scrollResetKey])

  const reduce = prefersReducedMotion()
  const slide = reduce
    ? { initial: { opacity: 0 }, animate: { opacity: 1 }, exit: { opacity: 0 }, transition: { duration: 0.001 } }
    : {
        initial: { y: '100%' },
        animate: { y: 0 },
        exit: { y: '100%' },
        transition: { duration: DUR_SHEET, ease: EASE_OUT },
      }

  const labelled = shown.header != null || shown.title != null

  return (
    <AnimatePresence>
      {open && (
        <motion.div className="g-sheet-layer" initial={false}>
          <motion.div
            className="g-sheet"
            data-size={size !== 'md' ? size : undefined}
            role="dialog"
            aria-modal="true"
            aria-labelledby={labelled ? titleId : undefined}
            ref={panelRef}
            tabIndex={-1}
            drag="y"
            dragControls={dragControls}
            dragListener={false}
            dragMomentum={false}
            dragConstraints={{ top: 0, bottom: 0 }}
            dragElastic={{ top: 0, bottom: 1 }}
            onDragEnd={(_, info) => {
              if (info.offset.y > DISMISS_OFFSET || info.velocity.y > DISMISS_VELOCITY) onClose()
            }}
            {...slide}
          >
            {/* the 28×2px bar is `.g-sheet-grab::before` — this is just the drag zone */}
            <div className="g-sheet-grab" onPointerDown={(e) => dragControls.start(e)} aria-hidden="true" />
            {labelled && (
              <div className="g-sheet-head">
                {shown.header != null ? (
                  <div className="g-sheet-title g-trunc" id={titleId}>
                    {shown.header}
                  </div>
                ) : (
                  <h2 className="g-sheet-title g-h2 g-trunc" id={titleId}>
                    {shown.title}
                  </h2>
                )}
                <div className="g-sheet-actions">
                  {shown.headerActions}
                  <button
                    type="button"
                    className={cx('g-btn', 'g-btn--quiet', 'g-btn--icon')}
                    onClick={onClose}
                    aria-label="Close"
                  >
                    <X size={18} />
                  </button>
                </div>
              </div>
            )}
            <div className="g-sheet-body" ref={bodyRef}>
              {shown.children}
            </div>
            {shown.footer && <div className="g-sheet-foot">{shown.footer}</div>}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  )
}
