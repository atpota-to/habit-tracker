import { useRef, useState } from 'react'
import { motion, useMotionValue, animate } from 'motion/react'
import { haptic } from '../utils/haptics.js'

const SNAP = { type: 'spring', stiffness: 550, damping: 45 }
const ACTION_W = 76 // px per revealed action

// Additive swipe-to-reveal-actions row. The row keeps all its normal controls;
// a left-swipe slides the content aside to reveal trailing action buttons (e.g.
// Delete) as an extra, native path. Implemented as a translated flex "track"
// (content 100% + actions off to the right, clipped) so the content needs no
// background and nothing bleeds through. Axis-locked drag leaves vertical
// scrolling untouched.
export default function SwipeRow({ actions = [], className = '', children }) {
  const x = useMotionValue(0)
  const [open, setOpen] = useState(false)
  const openRef = useRef(false)
  const width = Math.max(1, actions.length) * ACTION_W

  if (!actions.length) return <div className={className}>{children}</div>

  const setOpenState = (v) => {
    openRef.current = v
    setOpen(v)
  }
  const close = () => {
    animate(x, 0, SNAP)
    setOpenState(false)
  }
  const reveal = () => {
    animate(x, -width, SNAP)
    if (!openRef.current) haptic('warning')
    setOpenState(true)
  }

  return (
    <div className={`swipe-row${open ? ' open' : ''}${className ? ` ${className}` : ''}`}>
      <motion.div
        className="swipe-track"
        style={{ x }}
        drag="x"
        dragDirectionLock
        dragConstraints={{ left: -width, right: 0 }}
        dragElastic={{ left: 0.05, right: 0.12 }}
        onDragEnd={(_, info) => {
          const shouldOpen = info.offset.x < -width * 0.45 || info.velocity.x < -450
          if (shouldOpen) reveal()
          else close()
        }}
        onClickCapture={(e) => {
          // While revealed, the first tap just closes the row — don't also fire the
          // content's own click (edit/open). Capture beats inner handlers.
          if (openRef.current) {
            e.stopPropagation()
            e.preventDefault()
            close()
          }
        }}
      >
        <div className="swipe-front">{children}</div>
        <div className="swipe-actions" aria-hidden={!open}>
          {actions.map((a, i) => (
            <button
              key={i}
              type="button"
              className={`swipe-action${a.danger ? ' danger' : ''}`}
              tabIndex={open ? 0 : -1}
              onClick={() => {
                close()
                a.onAction()
              }}
            >
              {a.icon}
              <span>{a.label}</span>
            </button>
          ))}
        </div>
      </motion.div>
    </div>
  )
}
