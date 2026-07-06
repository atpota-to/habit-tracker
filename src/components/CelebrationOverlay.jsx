import { useEffect } from 'react'
import { motion, AnimatePresence, useReducedMotion } from 'motion/react'
import { useCelebration, clearCelebration } from '../state/celebrationStore.js'
import { haptic } from '../utils/haptics.js'

// A brief, non-blocking celebration: a pill (emoji + message) springs in center
// screen while confetti particles radiate out, then it auto-dismisses. Unlike the
// level-up sheet this never blocks — pointer-events are off so a log flow keeps
// going. Fired by GoalWatcher on goal-met / project-complete / streak milestones.
const N = 16
// Evenly-spread radial particles (deterministic — no per-render randomness).
// A completion is the ACCENT (docs/observatory.md), so the confetti stays on
// the signal — accent shades + the neutral data blue for spread — never the
// fixed-meaning positive(green)/negative(red) tokens.
const HUES = ['var(--color-accent)', 'var(--color-accent-strong)', 'var(--color-data)']
const PARTICLES = Array.from({ length: N }, (_, i) => {
  const ang = (i / N) * Math.PI * 2
  const dist = 96 + (i % 3) * 30
  return { x: Math.cos(ang) * dist, y: Math.sin(ang) * dist, hue: HUES[i % HUES.length] }
})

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
    <div className="celebrate-layer" aria-hidden="true">
      <AnimatePresence>
        {open && (
          <motion.div
            key={pending.id}
            className="celebrate-center"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.2 }}
          >
            {!reduce &&
              PARTICLES.map((p, i) => (
                <motion.span
                  key={i}
                  className="celebrate-dot"
                  style={{ background: p.hue }}
                  initial={{ x: 0, y: 0, scale: 0, opacity: 0 }}
                  animate={{ x: p.x, y: p.y, scale: [0, 1, 0.4], opacity: [0, 1, 0] }}
                  transition={{ duration: 0.95, delay: 0.02 * (i % 5), ease: [0.22, 1, 0.36, 1] }}
                />
              ))}
            <motion.div
              className="celebrate-pill"
              initial={{ scale: 0.88, opacity: 0, filter: 'blur(5px)' }}
              animate={{ scale: 1, opacity: 1, filter: 'blur(0px)' }}
              exit={{ opacity: 0, filter: 'blur(3px)' }}
              transition={{ duration: 0.34, ease: [0.22, 1, 0.36, 1] }}
            >
              <span className="celebrate-emoji">{pending.emoji || '🎉'}</span>
              <span className="celebrate-title">{pending.title}</span>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  )
}
