// Minimal theme controller. Two independent axes drive the palette:
//   • color mode   → data-theme-mode='light'|'dark'. In the Observatory these
//     mean DAY / NIGHT: the default choice 'system' is AUTO — the live sky —
//     so the mode follows the user's local CLOCK (light 08:00–18:30, see
//     utils/sky.js), not the OS. 'light'/'dark' pin a fixed day/night sky.
//     ('system' is kept as the stored value for preferences-lexicon compat.)
//   • color scheme → data-color-scheme='indigo'|… (the hue identity)
// Both are set on <html>, persisted to localStorage (fast pre-paint cache), and
// synced across devices via the preferences record. Components must read colors
// via the --color-* tokens in public/theme.css. SkyBackdrop keeps the auto mode
// current as time passes; this module only sets the boot state + choices.

import { DEFAULT_SCHEME, SCHEME_IDS } from '../constants/schemes.js'
import { DEFAULT_UI_STYLE, UI_STYLE_IDS } from '../constants/uiStyles.js'
import { skyAt } from './sky.js'

const MODE_KEY = 'tracker-color-mode'
const SCHEME_KEY = 'tracker-color-scheme'
const STYLE_KEY = 'tracker-ui-style'
const VALID = ['light', 'dark']

export function getMode() {
  const el = document.documentElement
  const current = el.getAttribute('data-theme-mode')
  if (VALID.includes(current)) return current
  return clockMode()
}

export function setMode(mode) {
  if (!VALID.includes(mode)) return
  document.documentElement.setAttribute('data-theme-mode', mode)
  try {
    localStorage.setItem(MODE_KEY, mode)
  } catch {}
}

export function toggleMode() {
  setMode(getMode() === 'light' ? 'dark' : 'light')
}

// 3-way choice for Settings: 'system' = auto (the live local-time sky).
export function getThemeChoice() {
  try {
    const s = localStorage.getItem(MODE_KEY)
    return s === 'light' || s === 'dark' ? s : 'system'
  } catch {
    return 'system'
  }
}
export function setThemeChoice(choice) {
  if (choice === 'system') {
    try {
      localStorage.removeItem(MODE_KEY)
    } catch {}
    document.documentElement.setAttribute('data-theme-mode', clockMode())
  } else {
    setMode(choice)
  }
  // SkyBackdrop listens and swaps the gradient (live ↔ pinned) immediately.
  try {
    window.dispatchEvent(new Event('tracker:themechoice'))
  } catch {}
}

// ---- color scheme (hue identity; orthogonal to light/dark) ----
export function getScheme() {
  const el = document.documentElement
  const current = el.getAttribute('data-color-scheme')
  if (SCHEME_IDS.includes(current)) return current
  try {
    const s = localStorage.getItem(SCHEME_KEY)
    if (SCHEME_IDS.includes(s)) return s
  } catch {}
  return DEFAULT_SCHEME
}

export function setScheme(scheme) {
  if (!SCHEME_IDS.includes(scheme)) return
  document.documentElement.setAttribute('data-color-scheme', scheme)
  try {
    localStorage.setItem(SCHEME_KEY, scheme)
  } catch {}
}

export function initScheme() {
  let saved = null
  try {
    saved = localStorage.getItem(SCHEME_KEY)
  } catch {}
  document.documentElement.setAttribute('data-color-scheme', SCHEME_IDS.includes(saved) ? saved : DEFAULT_SCHEME)
}

// ---- ui style (aesthetic identity; orthogonal to scheme + light/dark) ----
export function getUiStyle() {
  const el = document.documentElement
  const current = el.getAttribute('data-ui-style')
  if (UI_STYLE_IDS.includes(current)) return current
  try {
    const s = localStorage.getItem(STYLE_KEY)
    if (UI_STYLE_IDS.includes(s)) return s
  } catch {}
  return DEFAULT_UI_STYLE
}

export function setUiStyle(style) {
  if (!UI_STYLE_IDS.includes(style)) return
  document.documentElement.setAttribute('data-ui-style', style)
  try {
    localStorage.setItem(STYLE_KEY, style)
  } catch {}
}

export function initUiStyle() {
  let saved = null
  try {
    saved = localStorage.getItem(STYLE_KEY)
  } catch {}
  document.documentElement.setAttribute('data-ui-style', UI_STYLE_IDS.includes(saved) ? saved : DEFAULT_UI_STYLE)
}

// Day or night, by the user's local clock (the auto mode's authority).
function clockMode() {
  return skyAt(new Date()).mode
}

// Apply the saved/clock mode on boot. SkyBackdrop takes over from here and
// keeps the auto mode current as the sun moves (a minute-tick, not an OS
// media-query listener — the sky follows the clock now).
export function initTheme() {
  initScheme()
  initUiStyle()
  let saved = null
  try {
    saved = localStorage.getItem(MODE_KEY)
  } catch {}
  if (VALID.includes(saved)) {
    setMode(saved)
  } else {
    // No pin: set the attribute directly WITHOUT persisting — writing through
    // setMode here would stamp MODE_KEY and silently turn the live sky into a
    // permanent pin on first boot (getThemeChoice would never say 'system').
    document.documentElement.setAttribute('data-theme-mode', clockMode())
  }
}
