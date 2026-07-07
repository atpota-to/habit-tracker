import { useEffect, useId, useRef } from 'react'
import { motion, AnimatePresence, useDragControls } from 'motion/react'
import { X } from 'lucide-react'

// Drag past this far (px) or fling faster than this (px/s) to dismiss.
const DISMISS_OFFSET = 120
const DISMISS_VELOCITY = 700

// Body-scroll lock shared across all open sheets. Without it, touch-scrolling a
// sheet whose body doesn't need to scroll chains through to the page behind it
// (the panel is a fixed overlay but the window is still the scroll root).
//
// Lock `body` ONLY — never the documentElement. <html> is the viewport scroller
// (see 00-base.css), and making it `overflow:hidden` flips iOS into its shorter,
// non-scrollable layout-viewport regime — the very thing the app's permanent
// `--scroll-buffer` overflow works around — which shoves the sticky header + FAB
// up into the safe area the moment a sheet opens. Keeping <html> scrollable holds
// the regime steady; background scroll-through is instead blocked at the overlay
// surfaces via `touch-action`/`overscroll-behavior` in 40-sheet-forms.css.
//
// A ref count keeps stacked sheets (a sheet opening another) from unlocking early.
let _lockCount = 0
function lockBodyScroll() {
  if (typeof document === 'undefined') return
  if (_lockCount === 0) {
    document.body.style.overflow = 'hidden'
  }
  _lockCount++
}
function unlockBodyScroll() {
  if (typeof document === 'undefined') return
  _lockCount = Math.max(0, _lockCount - 1)
  if (_lockCount === 0) {
    document.body.style.overflow = ''
  }
}

// A sheet PANEL — bottom-sheet on mobile, centered modal on desktop (CSS handles
// the difference). The dim backdrop is NOT drawn here: it's a single shared layer
// owned by <SheetBackdrop> in Layout so that swapping one sheet for another
// animates the outgoing panel out over the same backdrop, instead of the incoming
// sheet's own backdrop instantly occluding it. The panel sits in a click-through
// layer above the backdrop; taps on empty space fall through to the backdrop's close.
//
// On mobile the panel can be dragged down by its handle to dismiss, like a native
// sheet: it tracks the finger, snaps back if you let go early (drag constraints),
// and slides away if you pull past the threshold or fling it.
export default function Sheet({ open, onClose, title, header, children, footer, scrollResetKey, headerActions }) {
  const dragControls = useDragControls()
  const panelRef = useRef(null)
  const bodyRef = useRef(null)
  const restoreRef = useRef(null)
  const titleId = useId()

  // Latch the last OPEN render's content so the close animation has something
  // to show. Closing a sheet nulls the uiStore state, which clears the props
  // driving the body (uri/item → null) in the very same render that starts the
  // exit — without the latch the panel slides away visibly empty, which reads
  // as an instant blink instead of a close. While exiting we keep rendering
  // the latched snapshot; once AnimatePresence removes the layer it's dropped
  // on the next open.
  const latched = useRef({ title, header, children, footer, headerActions })
  if (open) latched.current = { title, header, children, footer, headerActions }
  const shown = open ? { title, header, children, footer, headerActions } : latched.current

  // Dialog focus management: moving focus into the panel on open keeps keyboard
  // and screen-reader users out of the dimmed page behind it (Escape already
  // works via the shared backdrop's listener); on close, focus returns to the
  // control that opened the sheet.
  useEffect(() => {
    if (open) {
      restoreRef.current = document.activeElement
      // Focus after the mount tick so autoFocus inputs inside the sheet win.
      const t = setTimeout(() => {
        const panel = panelRef.current
        if (panel && !panel.contains(document.activeElement)) panel.focus()
      }, 0)
      return () => clearTimeout(t)
    }
    const prev = restoreRef.current
    if (prev && typeof prev.focus === 'function' && document.contains(prev)) prev.focus()
    restoreRef.current = null
  }, [open])

  // Lock the page behind the sheet while it's open so touch scrolls stay in the
  // sheet instead of scrolling the page underneath.
  useEffect(() => {
    if (!open) return
    lockBodyScroll()
    return unlockBodyScroll
  }, [open])

  // Always show the top of the body when the sheet opens AND whenever its
  // content changes step (multi-step wizards pass `scrollResetKey={step}`).
  // The `.sheet-body` scroller is one persistent node across a wizard's steps,
  // so without this the scroll offset from step 1 (e.g. a scrolled preset list)
  // carries into step 2. Runs post-commit, so it also undoes any scroll nudge
  // from a fresh step's autoFocus input.
  useEffect(() => {
    if (open && bodyRef.current) bodyRef.current.scrollTop = 0
  }, [open, scrollResetKey])

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="sheet-layer"
          // The layer never fades: the entrance IS the panel's slide (y below),
          // and Safari defers compositing the panel's glass backdrop-filter
          // while an ancestor opacity animation runs — an entry fade here made
          // the sheet's blur pop in late. Exit likewise holds full opacity so
          // the slide-out doesn't read as an abrupt blink.
          initial={{ opacity: 1 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 1 }}
          transition={{ duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
        >
          <motion.div
            className="sheet"
            role="dialog"
            aria-modal="true"
            aria-labelledby={shown.header != null || shown.title != null ? titleId : undefined}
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
            initial={{ y: '100%' }}
            animate={{ y: 0 }}
            exit={{ y: '100%' }}
            transition={{ duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
          >
            <div className="sheet-handle-hit" onPointerDown={(e) => dragControls.start(e)} aria-hidden="true">
              <div className="sheet-handle" />
            </div>
            {(shown.header != null || shown.title != null) && (
              <div className="sheet-head">
                {shown.header != null ? (
                  <div className="sheet-head-custom" id={titleId}>
                    {shown.header}
                  </div>
                ) : (
                  <h2 id={titleId}>{shown.title}</h2>
                )}
                {shown.headerActions != null && (
                  <div className="sheet-head-actions">{shown.headerActions}</div>
                )}
                <button className="btn btn-icon btn-ghost" onClick={onClose} aria-label="Close">
                  <X size={18} />
                </button>
              </div>
            )}
            <div className="sheet-body" ref={bodyRef}>{shown.children}</div>
            {shown.footer && <div className="sheet-foot">{shown.footer}</div>}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  )
}
