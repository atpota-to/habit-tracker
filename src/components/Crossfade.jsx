import { motion, AnimatePresence } from 'motion/react'
import { FOCUS } from '../utils/motion.js'

// Shared skeleton→content transition: the cloud-mist skeleton dissolves and the
// real content RESOLVES INTO FOCUS (blur → sharp), like the telescope finding
// its subject — no rise, no pop (docs/observatory.md — Motion). `initial={false}`
// means a cache-warm mount (content shown immediately) does NOT animate; only a
// later state swap does. RISE keeps its historical name — every loading→loaded
// call site imports it — but its move is now the focus pull.
export const RISE = FOCUS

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
