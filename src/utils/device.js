// Device capability helpers.

// True on touch-primary devices (phones/tablets), where auto-focusing an input
// would pop the on-screen keyboard unprompted and shove the layout around. We
// gate `autoFocus` on this so the keyboard only appears after a deliberate tap;
// desktop (fine pointer) keeps the convenience of a pre-focused field.
export function isTouchDevice() {
  if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') return false
  return window.matchMedia('(pointer: coarse)').matches
}

// True where the Screen Wake Lock API is available (Chrome/Edge/Android, and
// desktop Chrome; NOT older iOS Safari). Gates the keep-awake toggle so it only
// shows where it can actually work.
export function isWakeLockSupported() {
  return typeof navigator !== 'undefined' && 'wakeLock' in navigator
}
