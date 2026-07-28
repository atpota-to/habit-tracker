import { useEffect } from 'react'
import { motion, AnimatePresence, useReducedMotion } from 'motion/react'
import { useCelebration, clearCelebration } from '../state/celebrationStore.js'
import { haptic } from '../utils/haptics.js'

// A brief, non-blocking celebration: one accent-edged strip in the middle of the
// screen that fades in, holds, and goes. Unlike the level-up sheet this never
// blocks — pointer-events are off so a log flow keeps going. Fired by GoalWatcher
// on goal-met / project-complete / streak milestones.
//
// GRAIN: no confetti, no particles, no pop. A completion is a DERIVED value, so
// it reads in the accent (`.g-toast--ac`) and nothing else changes.
export default function CelebrationOverlay() {
  const { pending } = useCelebration()
  const reduce = useReducedMotion()
  const open = !!pending

  useEffect(() => {
    if (!pending) return
    haptic('celebrate')
    const t = setTimeout(clearCelebration, reduce ? 1300 : 1900)
    return () => clearTimeout(t)
  }, [pending, reduce])

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 'var(--gut)',
        pointerEvents: 'none',
      }}
      aria-hidden="true"
    >
      <AnimatePresence>
        {open && (
          <motion.div
            key={pending.id}
            className="g-toast g-toast--ac"
            initial={{ opacity: 0, y: reduce ? 0 : 6 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0 }}
            transition={{ duration: reduce ? 0.001 : 0.18, ease: [0.22, 1, 0.36, 1] }}
          >
            <span className="g-inline">
              <span>{pending.emoji || '🎉'}</span>
              <span className="g-v g-v--ac">{pending.title}</span>
            </span>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  )
}
