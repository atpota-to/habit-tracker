import { useEffect } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { TrendingUp } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { useLevelUp, closeLevelUp } from '../state/levelStore.js'

// Celebratory "Level up!" sheet. Fired by LevelWatcher when the derived level
// crosses a threshold the user hasn't seen yet. Shows the new level, rank, and
// any rewards (unlocked themes) earned along the way. Purely cosmetic.
export default function LevelUpSheet() {
  const { pending } = useLevelUp()
  const open = !!pending
  const to = pending?.to ?? 1
  const title = pending?.title
  const schemes = pending?.schemes || []
  const newTitle = pending?.newTitle

  // Own the backdrop + scroll-lock/Escape since this sheet fires outside the
  // uiStore sheet registry that Layout's shared SheetBackdrop tracks.
  useEffect(() => {
    if (!open) return
    const onKey = (e) => e.key === 'Escape' && closeLevelUp()
    document.addEventListener('keydown', onKey)
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.removeEventListener('keydown', onKey)
      document.body.style.overflow = prev
    }
  }, [open])

  return (
    <>
      <AnimatePresence>
        {open && (
          <motion.div
            className="sheet-backdrop"
            onClick={closeLevelUp}
            // No entry fade — Safari defers the scrim's backdrop-filter inside
            // an opacity-animated ancestor (the blur popped in late). The scrim
            // fades itself in via the sheet-scrim-in keyframes.
            initial={{ opacity: 1 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.2 }}
          >
            <div className="sheet-scrim" aria-hidden="true" />
          </motion.div>
        )}
      </AnimatePresence>
      <Sheet open={open} onClose={closeLevelUp} title={null} footer={
        <button className="btn btn-primary grow" onClick={closeLevelUp}>Continue</button>
      }>
      <div className="levelup center">
        <div className="levelup-spark" aria-hidden="true">
          {[...Array(6)].map((_, i) => (
            <motion.span
              key={i}
              className="levelup-spark-dot"
              initial={{ opacity: 0, scale: 0 }}
              animate={{ opacity: [0, 1, 0], scale: [0, 1.2, 0.6], y: [-4, -26 - i * 3, -34] }}
              transition={{ duration: 1.1, delay: 0.1 + i * 0.06, repeat: Infinity, repeatDelay: 0.7 }}
            />
          ))}
          <motion.div
            className="levelup-ring"
            initial={{ scale: 0.6, opacity: 0 }}
            animate={{ scale: 1, opacity: 1 }}
            transition={{ type: 'spring', stiffness: 260, damping: 16 }}
          >
            <span className="levelup-num tnum">{to}</span>
          </motion.div>
        </div>

        <div className="levelup-kicker">
          <TrendingUp size={14} /> Level up!
        </div>
        <h2 className="levelup-title">You reached Level {to}</h2>
        {title && <div className="muted">You’re now {title}</div>}

        {(schemes.length > 0 || newTitle) && (
          <div className="levelup-rewards">
            <div className="tiny strong secondary" style={{ textAlign: 'center' }}>Unlocked</div>
            {newTitle && (
              <div className="levelup-reward">
                <span className="levelup-reward-icon">🎖️</span>
                <span className="small">New rank: <strong>{newTitle}</strong></span>
              </div>
            )}
            {schemes.map((s) => (
              <div className="levelup-reward" key={s.id}>
                <span className="scheme-dot" style={{ background: s.swatch }} />
                <span className="small"><strong>{s.label}</strong> theme — pick it in Settings</span>
              </div>
            ))}
          </div>
        )}
      </div>
      </Sheet>
    </>
  )
}
