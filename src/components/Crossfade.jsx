import { AnimatePresence, motion } from 'motion/react'
import { EASE_OUT } from './grain/constants.js'

// The skeleton→content transition, GRAIN edition: a plain opacity crossfade.
// No blur, no rack focus, no y-slide — a value settles, it does not perform.
// `RISE` keeps its historical name because every loading→loaded call site
// spreads it onto a motion element; it is now opacity only.
export const RISE = {
  initial: { opacity: 0 },
  animate: { opacity: 1 },
  exit: { opacity: 0, transition: { duration: 0.12, ease: EASE_OUT } },
  transition: { duration: 0.18, ease: EASE_OUT },
}

// Crossfade between keyed states. `id` changes (e.g. 'loading' → 'content')
// drive the transition; children for a given id render inside the animated box.
// `initial={false}` means a cache-warm mount (content shown immediately) does
// NOT animate; only a later state swap does. popLayout keeps the outgoing
// skeleton out of the flow so the real content takes its place immediately.
export default function Crossfade({ id, className, style, children }) {
  return (
    <AnimatePresence mode="popLayout" initial={false}>
      <motion.div key={id} className={className} style={style} {...RISE}>
        {children}
      </motion.div>
    </AnimatePresence>
  )
}
