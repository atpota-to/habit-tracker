import { useEffect } from 'react'
import { useCelebration, clearCelebration } from '../state/celebrationStore.js'
import { haptic } from '../utils/haptics.js'
import { prefersReducedMotion } from '../utils/geom.js'

// A brief, non-blocking celebration: one inverted strip in the middle of the
// screen that fades in, holds, and goes. Unlike the level-up sheet this never
// blocks — pointer-events are off so a log flow keeps going. Fired by
// GoalWatcher on goal-met / project-complete / streak milestones.
//
// MULTITRACK: no confetti, no particles, no pop, and no colour — a completed
// goal is DERIVED, and a derived value reads in ink (§J bans the accent and
// the success green). It borrows the toast's paper-on-ink so it is obviously
// the same voice, one beat louder, and the toast's own `mt-fade` entrance
// (§A.5) — a CSS animation the stylesheet already zeroes under
// prefers-reduced-motion.
export default function CelebrationOverlay() {
  const { pending } = useCelebration()

  useEffect(() => {
    if (!pending) return
    haptic('celebrate')
    const t = setTimeout(clearCelebration, prefersReducedMotion() ? 1300 : 1900)
    return () => clearTimeout(t)
  }, [pending])

  if (!pending) return null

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
      <div key={pending.id} className="mt-toast">
        <span className="mt-num">{pending.title}</span>
      </div>
    </div>
  )
}
