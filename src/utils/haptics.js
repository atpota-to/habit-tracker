// Subtle haptic feedback via the Vibration API. A single vocabulary of named
// intents keeps call sites intent-first (haptic('success')) instead of hardcoding
// vibration patterns. No-ops gracefully where unsupported — notably iOS
// Safari/PWA, which does not expose navigator.vibrate at all, so this only fires
// on Android and other supporting engines. Respects the user's Settings toggle
// (setHapticsEnabled) and the OS reduced-motion preference.
import { prefersReducedMotion } from './motion.js'

const supported = typeof navigator !== 'undefined' && typeof navigator.vibrate === 'function'
let enabled = true

// Deliberately gentle — long buzzes read as errors, not polish.
const PATTERNS = {
  select: 4, // tab switch, chip pick
  light: 8, // a tap landed (log saved, like)
  medium: 14, // a state flip (toggle done, drag pickup)
  heavy: 20, // a drop / commit
  success: [10, 40, 14], // goal met, milestone complete
  warning: [8, 30, 8], // destructive reveal
  celebrate: [12, 30, 12, 30, 24], // level up / streak burst
}

export function setHapticsEnabled(v) {
  enabled = v !== false
}

export function isHapticsSupported() {
  return supported
}

export function haptic(kind = 'light') {
  if (!enabled || !supported || prefersReducedMotion()) return
  try {
    navigator.vibrate(PATTERNS[kind] ?? PATTERNS.light)
  } catch {
    /* some engines throw if called without a user gesture — ignore */
  }
}
