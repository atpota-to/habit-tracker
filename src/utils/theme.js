// Minimal theme controller. Two independent axes drive the palette:
//   • color mode   → data-theme-mode='light'|'dark'. In Grain these mean DAY /
//     NIGHT PAPER: the default choice 'system' is AUTO, so the mode follows the
//     user's local CLOCK (light 08:00–18:30 — the thresholds still live in
//     utils/sky.js), not the OS. 'light'/'dark' pin a fixed paper.
//     ('system' is kept as the stored value for preferences-lexicon compat.)
//   • color scheme → data-color-scheme='sky'|… (the accent hue identity; in
//     Grain a scheme moves ONLY the accent — paper and ink are constant.)
// Both are set on <html>, persisted to localStorage (fast pre-paint cache), and
// synced across devices via the preferences record. Components must read colors
// via the --color-* tokens in public/theme.css.
//
// A mode change also repaints the inline <html> background and the theme-color
// meta that index.html's pre-paint script seeds — see applyMode below; App.jsx
// re-applies the 'system' choice on a minute tick so auto follows the clock.

import { DEFAULT_SCHEME, SCHEME_IDS } from '../constants/schemes.js'
import { DEFAULT_UI_STYLE, UI_STYLE_IDS } from '../constants/uiStyles.js'
import { skyAt } from './sky.js'

const MODE_KEY = 'tracker-color-mode'
const SCHEME_KEY = 'tracker-color-scheme'
const STYLE_KEY = 'tracker-ui-style'
const VALID = ['light', 'dark']

// Grain paper — `--pa` in public/theme.css. Paper is the ONE background colour
// in the app and is constant across all twelve schemes (a scheme only moves the
// accent hue), so these two hexes are the whole palette here. They are the same
// literals the pre-paint script in index.html writes; keep the three in step.
const PAPER = { light: '#DEDCD6', dark: '#1C1D1B' }

// Set the mode everywhere it has to land — not just the attribute.
//
//   1. `data-theme-mode` on <html>: what every stylesheet keys off.
//   2. The INLINE <html> background: index.html's pre-paint script writes it so
//      the very first frame is paper rather than white. Nothing else ever
//      cleared it, so after a theme flip the stale colour kept showing through
//      iOS scroll bounce (and behind the app in the standalone PWA) while the
//      body underneath had already repainted.
//   3. <meta name="theme-color">: the status-bar / browser-chrome tint.
//
// Every path that changes the mode goes through here — the pin, the 3-way
// choice, the boot, and the by-clock auto tick — so the three can't drift.
function applyMode(mode) {
  const el = document.documentElement
  el.setAttribute('data-theme-mode', mode)
  const paper = PAPER[mode] || PAPER.light
  el.style.background = paper
  let meta = document.querySelector('meta[name="theme-color"]')
  if (!meta) {
    meta = document.createElement('meta')
    meta.setAttribute('name', 'theme-color')
    document.head.appendChild(meta)
  }
  meta.setAttribute('content', paper)
}

export function getMode() {
  const el = document.documentElement
  const current = el.getAttribute('data-theme-mode')
  if (VALID.includes(current)) return current
  return clockMode()
}

export function setMode(mode) {
  if (!VALID.includes(mode)) return
  applyMode(mode)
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
    applyMode(clockMode())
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
    // No pin: apply the mode WITHOUT persisting — writing through setMode here
    // would stamp MODE_KEY and silently turn auto into a permanent pin on first
    // boot (getThemeChoice would never say 'system' again).
    applyMode(clockMode())
  }
}
