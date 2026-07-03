import { motion, AnimatePresence } from 'motion/react'

// Shared skeleton→content crossfade. The outgoing state fades out while the
// incoming one fades and rises gently in — no abrupt swap. `initial={false}`
// means a cache-warm mount (content shown immediately) does NOT animate; only a
// later state swap does. The curve matches TrackersView's RISE and the sheet
// transitions, so every loading→loaded transition in the app feels the same.
export const RISE = {
  initial: { opacity: 0, y: 8 },
  animate: { opacity: 1, y: 0 },
  exit: { opacity: 0 },
  transition: { duration: 0.3, ease: [0.22, 1, 0.36, 1] },
}

// Crossfade between keyed states. `id` changes (e.g. 'loading' → 'content')
// drive the transition; children for a given id render inside the animated box.
export default function Crossfade({ id, className, style, children }) {
  return (
    <AnimatePresence mode="wait" initial={false}>
      <motion.div key={id} className={className} style={style} {...RISE}>
        {children}
      </motion.div>
    </AnimatePresence>
  )
}
