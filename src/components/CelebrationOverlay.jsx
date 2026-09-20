import { useEffect } from 'react'
import { motion, AnimatePresence, useReducedMotion } from 'motion/react'
import { useCelebration, clearCelebration } from '../state/celebrationStore.js'
import { haptic } from '../utils/haptics.js'

// A brief, non-blocking celebration: one inverted strip in the middle of the
// screen that fades in, holds, and goes. Unlike the level-up sheet this never
// blocks — pointer-events are off so a log flow keeps going. Fired by
// GoalWatcher on goal-met / project-complete / streak milestones.
//
// MULTITRACK: no confetti, no particles, no pop, and no colour — a completed
// goal is DERIVED, and a derived value reads in ink (§J bans the accent and
// the success green). It borrows the toast's paper-on-ink so it is obviously
// the same voice, one beat louder.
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
        zIndex: 61,
      }}
      aria-hidden="true"
    >
      <AnimatePresence>
        {open && (
          <motion.div
            key={pending.id}
            className="mt-toast"
            initial={{ opacity: 0, y: reduce ? 0 : 6 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0 }}
            transition={{ duration: reduce ? 0.001 : 0.18, ease: [0.22, 1, 0.36, 1] }}
          >
            <span className="mt-num">{pending.title}</span>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  )
}
