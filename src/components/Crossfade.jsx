import { motion, AnimatePresence } from 'motion/react'
import { FOCUS } from '../utils/motion.js'

// Shared skeleton→content transition — a RACK FOCUS (docs/observatory.md —
// Motion): mode="popLayout" pops the outgoing mist out of the layout so the
// real content takes its place IMMEDIATELY, still blurred, and the two overlap
// — the mist deepens and dissolves while the content resolves beneath it. The
// switch happens while everything is out of focus; there is never a crisp
// empty frame. `initial={false}` means a cache-warm mount (content shown
// immediately) does NOT animate; only a later state swap does. RISE keeps its
// historical name — every loading→loaded call site imports it.
export const RISE = FOCUS

// Crossfade between keyed states. `id` changes (e.g. 'loading' → 'content')
// drive the transition; children for a given id render inside the animated box.
export default function Crossfade({ id, className, style, children }) {
  return (
    <AnimatePresence mode="popLayout" initial={false}>
      <motion.div key={id} className={className} style={style} {...RISE}>
        {children}
      </motion.div>
    </AnimatePresence>
  )
}
