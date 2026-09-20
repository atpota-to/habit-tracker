/**
 * The last of the presentation-layer pure helpers that used to live in
 * `src/utils/grain.js` and `src/utils/motion.js`. Both files are gone: the
 * geometry/format helpers (clamp, snapToStep, pctStr, hhmm, initials) moved
 * into `src/components/mt/num.js` with the primitives that run them, and
 * `cx` into `src/components/mt/cx.js` (docs/multitrack.md §0.2). What is left
 * is the one helper a store or a util — not a component — has to be able to
 * ask for, so it cannot be a React hook.
 *
 * Zero imports, zero React, no JSX.
 */

/**
 * Reduced-motion for non-hook contexts (imperative haptics, celebration
 * bursts). Components use the CSS in `00-base.css`, which already zeroes
 * every transition for these users; imperative bursts are not covered by a
 * stylesheet, so they gate on this.
 */
export function prefersReducedMotion() {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
  return window.matchMedia('(prefers-reduced-motion: reduce)').matches
}
