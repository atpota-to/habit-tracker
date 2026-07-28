import { useRef, useState } from 'react'
import { motion, useMotionValue, animate } from 'motion/react'
import { haptic } from '../utils/haptics.js'
import { cx } from '../utils/grain.js'
import Btn from './grain/Btn.jsx'

const SNAP = { type: 'spring', stiffness: 550, damping: 45 }
const ACTION_W = 76 // px per revealed action

// Additive swipe-to-reveal-actions row. The row keeps all its normal controls; a
// left-swipe slides the content aside to reveal trailing action buttons (e.g.
// Delete) as an extra, native path. Implemented as a translated flex "track"
// (content 100% + actions off to the right, clipped) so the content needs no
// background and nothing bleeds through. Axis-locked drag leaves vertical
// scrolling untouched.
//
// GRAIN: the revealed actions are bordered rectangles — no coloured slab, no
// radius. Destructive ones read in `--neg`, which is the only thing red means.
//
// TOUCH-ACTION (verified): `drag="x"` makes motion write `touch-action: pan-y`
// onto the dragged element itself (framer-motion `useHTMLProps` — `pan-${drag
// === 'x' ? 'y' : 'x'}`), which is exactly the value §D.3 requires of a
// horizontal gesture surface. Vertical page/sheet scrolling from on top of a
// swipe row is therefore untouched, and `dragDirectionLock` stops a mostly
// vertical drag from sliding the row sideways on the way past. Do NOT pass a
// `style.touchAction` here expecting it to win — motion assigns it after the
// caller's style object.
//
// Never wrap a SCRUB or STRATA row in this: both are horizontal `pan-y`
// mechanics and the two gestures would compete for the same axis. Everything it
// does wrap (list pages, sessions, matches, history days, table-free data rows)
// has no horizontal mechanic of its own, so the axis is free. It also must not
// go inside a `.g-scroll-x` container, whose `touch-action: pan-x` is the
// opposite axis budget.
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
    <div className={cx(className)} style={{ position: 'relative', overflow: 'hidden' }}>
      <motion.div
        style={{ x, display: 'flex', alignItems: 'stretch', width: '100%' }}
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
        <div style={{ width: '100%', flex: 'none', minWidth: 0 }}>{children}</div>
        <div style={{ display: 'flex', flex: 'none' }} aria-hidden={!open}>
          {actions.map((a, i) => (
            <Btn
              key={i}
              size="sm"
              variant={a.danger ? 'danger' : 'default'}
              icon={a.icon}
              tabIndex={open ? 0 : -1}
              style={{ width: ACTION_W, flexDirection: 'column', gap: 'var(--sp-2)' }}
              onClick={() => {
                close()
                a.onAction()
              }}
            >
              {a.label}
            </Btn>
          ))}
        </div>
      </motion.div>
    </div>
  )
}
