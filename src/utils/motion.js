// Reduced-motion helper for non-hook contexts (imperative celebration/haptic
// triggers). Components can use motion/react's own useReducedMotion() hook; this
// is the plain-function equivalent for stores/utils. The CSS in 00-base.css
// already zeroes transitions for reduced-motion users, but framer's JS-driven
// transforms and our imperative bursts are not covered by that, so we gate them here.
export function prefersReducedMotion() {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches
}
