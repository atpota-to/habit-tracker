// Handedness. Sets data-hand on <html>; CSS mirrors the thumb-zone controls.
// Default 'right' (right-hand optimized); user can switch to 'left' in Settings.

const HAND_KEY = 'tracker-hand'
const VALID = ['right', 'left']

function stored() {
  try {
    const s = localStorage.getItem(HAND_KEY)
    return VALID.includes(s) ? s : 'right'
  } catch {
    return 'right'
  }
}

export function getHand() {
  const el = document.documentElement.getAttribute('data-hand')
  if (VALID.includes(el)) return el
  return stored()
}

export function setHand(hand) {
  if (!VALID.includes(hand)) return
  document.documentElement.setAttribute('data-hand', hand)
  try {
    localStorage.setItem(HAND_KEY, hand)
  } catch {}
}

// Apply on boot (the index.html pre-paint script also does this to avoid a flash).
export function initHand() {
  document.documentElement.setAttribute('data-hand', stored())
}
