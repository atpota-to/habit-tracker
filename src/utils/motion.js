// The Observatory motion vocabulary (docs/observatory.md — Motion).
//
// One idea, everywhere: THE CAMERA MOVES, ELEMENTS DON'T PERFORM. Changing
// pages pans the view across the sky; loading is a defocused state that
// resolves into focus; sheets are ground objects that rise and drop. Nothing
// pops, bounces or overshoots — those were the old app's moves.
//
// Framer-motion can't read CSS custom properties, so the shared timing lives
// here as JS values; CSS partials mirror the same curve as --ease-out.

export const EASE_GLIDE = [0.22, 1, 0.36, 1]
export const EASE_EXIT = 'easeIn'

// Loading → loaded: the content sharpens into focus out of the skeleton mist.
// Slowish on purpose — refocusing an instrument takes a beat. The exit stays
// BLURRED all the way out (it deepens, never sharpens) so that under an
// overlapping AnimatePresence (Crossfade's popLayout) the swap reads as one
// rack focus: the mist dissolves while the real content, already in place
// and still blurred, resolves beneath it.
export const FOCUS = {
  initial: { opacity: 0, filter: 'blur(9px)' },
  animate: { opacity: 1, filter: 'blur(0px)' },
  exit: { opacity: 0, filter: 'blur(9px)', transition: { duration: 0.3, ease: EASE_EXIT } },
  transition: { duration: 0.5, ease: EASE_GLIDE },
}

// A small confirmation mark materializing (a kept check, a like fill): sharpen
// and settle — deliberate, no spring overshoot.
export const MATERIALIZE = {
  initial: { opacity: 0, scale: 0.8, filter: 'blur(3px)' },
  animate: { opacity: 1, scale: 1, filter: 'blur(0px)' },
  transition: { duration: 0.26, ease: EASE_GLIDE },
}

// The tab-to-tab camera pan (RoutedPages): how far the view travels and how
// far the star field drifts the OPPOSITE way per switch (parallax — the sky
// is farther away than the instruments, so it moves less).
export const PAN_DISTANCE = 44
export const PAN_EXIT_DISTANCE = 34
export const SKY_PARALLAX_STEP = 18
export const SKY_PARALLAX_MAX = 64

// Reduced-motion helper for non-hook contexts (imperative celebration/haptic
// triggers). Components can use motion/react's own useReducedMotion() hook; this
// is the plain-function equivalent for stores/utils. The CSS in 00-base.css
// already zeroes transitions for reduced-motion users, but framer's JS-driven
// transforms and our imperative bursts are not covered by that, so we gate them here.
export function prefersReducedMotion() {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches
}
