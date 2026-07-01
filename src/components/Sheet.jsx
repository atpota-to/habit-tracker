import { motion, AnimatePresence, useDragControls } from 'motion/react'
import { X } from 'lucide-react'

// Drag past this far (px) or fling faster than this (px/s) to dismiss.
const DISMISS_OFFSET = 120
const DISMISS_VELOCITY = 700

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
// The entrance eases out (fast then settling) so the sheet feels snappy to
// arrive; the exit eases in (slow then accelerating) over a touch longer so the
// slide-down actually reads instead of vanishing in a single frame.
const ENTER_TRANSITION = { duration: 0.3, ease: [0.22, 1, 0.36, 1] }
const EXIT_TRANSITION = { duration: 0.34, ease: [0.4, 0, 1, 1] }

export default function Sheet({ open, onClose, title, children, footer }) {
  const dragControls = useDragControls()

  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="sheet-layer"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={ENTER_TRANSITION}
        >
          <motion.div
            className="sheet"
            role="dialog"
            aria-modal="true"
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
            exit={{ y: '100%', transition: EXIT_TRANSITION }}
            transition={ENTER_TRANSITION}
          >
            <div className="sheet-handle-hit" onPointerDown={(e) => dragControls.start(e)} aria-hidden="true">
              <div className="sheet-handle" />
            </div>
            {title != null && (
              <div className="sheet-head">
                <h2>{title}</h2>
                <button className="btn btn-icon btn-ghost" onClick={onClose} aria-label="Close">
                  <X size={18} />
                </button>
              </div>
            )}
            <div className="sheet-body">{children}</div>
            {footer && <div className="sheet-foot">{footer}</div>}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  )
}
