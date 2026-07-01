import { useEffect } from 'react'
import { motion, AnimatePresence, useMotionValue, useTransform, useDragControls, animate } from 'motion/react'
import { X } from 'lucide-react'

// Drag past this far (px) or fling faster than this (px/s) to dismiss.
const DISMISS_OFFSET = 120
const DISMISS_VELOCITY = 700

// Bottom-sheet on mobile, centered modal on desktop (CSS handles the difference).
// On mobile the sheet can be dragged down by its handle to dismiss, like a
// native sheet: it tracks the finger, snaps back if you let go early, and slides
// away if you pull past the threshold or fling it.
export default function Sheet({ open, onClose, title, children, footer }) {
  const dragControls = useDragControls()
  // Live drag distance (px, >= 0) — drives the backdrop dim while dragging.
  const dragY = useMotionValue(0)
  const scrimOpacity = useTransform(dragY, [0, 360], [1, 0.2])

  useEffect(() => {
    if (!open) return
    const onKey = (e) => {
      if (e.key === 'Escape') onClose()
    }
    document.addEventListener('keydown', onKey)
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', onKey)
      document.body.style.overflow = prev
    }
  }, [open, onClose])

  return (
    <AnimatePresence onExitComplete={() => dragY.set(0)}>
      {open && (
        <motion.div
          className="sheet-backdrop"
          onClick={onClose}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.2 }}
        >
          <motion.div className="sheet-scrim" style={{ opacity: scrimOpacity }} aria-hidden="true" />
          <motion.div
            className="sheet"
            role="dialog"
            aria-modal="true"
            onClick={(e) => e.stopPropagation()}
            drag="y"
            dragControls={dragControls}
            dragListener={false}
            dragMomentum={false}
            dragConstraints={{ top: 0, bottom: 0 }}
            dragElastic={{ top: 0, bottom: 1 }}
            onDrag={(_, info) => dragY.set(Math.max(0, info.offset.y))}
            onDragEnd={(_, info) => {
              if (info.offset.y > DISMISS_OFFSET || info.velocity.y > DISMISS_VELOCITY) {
                onClose()
              } else {
                animate(dragY, 0, { type: 'spring', stiffness: 550, damping: 45 })
              }
            }}
            initial={{ y: '100%' }}
            animate={{ y: 0 }}
            exit={{ y: '100%' }}
            transition={{ duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
          >
            <div
              className="sheet-handle-hit"
              onPointerDown={(e) => dragControls.start(e)}
              aria-hidden="true"
            >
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
