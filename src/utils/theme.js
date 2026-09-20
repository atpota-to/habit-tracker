// Minimal theme controller. Two independent axes are still written to <html>,
// though in Multitrack only the first of them changes anything visible:
//   • color mode   → data-theme-mode='light'|'dark' = DAY / NIGHT PAPER. The
//     CHOICE is two-state and the toggle is one tap between them. There is no
//     'system'/auto option: an account that never chose (no pin stored) simply
//     gets the clock's paper (light 08:00–18:30 — the two thresholds are
//     clockMode below) until the first explicit choice pins one. 'system'
//     survives ONLY as a legacy stored value (old devices' synced preferences
//     records, the preserved lexicon enum): it means "no pin" and resolves
//     through the clock.
//   • color scheme → data-color-scheme='sky'|… . All twelve ids are preserved
//     (they are a lexicon enum and four are progression rewards) but NO CSS
//     keys off the attribute any more: a scheme changes nothing visible, and
//     the Settings row says so. Colour in Multitrack names the TRACK, via the
//     six tape labels.
// Both are set on <html> and persisted to localStorage (the fast pre-paint
// cache), and synced across devices via the preferences record. Components
// read colour through the tokens in public/theme.css, never a literal.
//
// A mode change also repaints the inline <html> background and the theme-color
// meta that index.html's pre-paint script seeds — see applyMode below; App.jsx
// calls refreshAutoTheme on a minute tick so an UNPINNED account's paper still
// follows the clock while the app stays open.

import { DEFAULT_SCHEME, SCHEME_IDS } from '../constants/schemes.js'
import { DEFAULT_UI_STYLE, UI_STYLE_IDS } from '../constants/uiStyles.js'

const MODE_KEY = 'tracker-color-mode'
const SCHEME_KEY = 'tracker-color-scheme'
const STYLE_KEY = 'tracker-ui-style'
const VALID = ['light', 'dark']

// Multitrack paper — `--pa` in public/theme.css. Paper is the ONE background
// colour in the app and is constant across every scheme (a scheme now changes
// nothing visible at all), so these two hexes are the whole palette here. They
// are the same literals the pre-paint script in index.html and the PWA
// manifest in vite.config.js write; keep the four in step.
const PAPER = { light: '#ECEBE6', dark: '#1C1D1F' }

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

// The two-state choice for Settings and the dock toggle. Always returns
// 'light' or 'dark': the stored pin when there is one, else the clock's paper
// (the un-chosen default) — so a picker always has a selected cell and the
// first tap simply pins what's already showing (or the other one).
export function getThemeChoice() {
  try {
    const s = localStorage.getItem(MODE_KEY)
    if (VALID.includes(s)) return s
  } catch {}
  return clockMode()
}
export function setThemeChoice(choice) {
  if (choice === 'system') {
    // LEGACY value only — an old device's synced record. Never offered and
    // never written anew: clear the pin and let the clock decide, exactly
    // like the un-chosen default.
    try {
      localStorage.removeItem(MODE_KEY)
    } catch {}
    applyMode(clockMode())
  } else {
    if (!VALID.includes(choice)) return
    setMode(choice)
  }
  // The dock's toggle listens and re-reads the mode immediately.
  try {
    window.dispatchEvent(new Event('tracker:themechoice'))
  } catch {}
}

// Keep an UNPINNED account's paper on the clock while the app stays open —
// App.jsx ticks this every minute and on visibility-restore (a PWA resumed
// from the background may have missed hours). A pinned mode is never touched,
// and the un-pinned re-derive is applied WITHOUT persisting (writing a pin
// here would silently freeze the clock default on whatever it last said).
export function refreshAutoTheme() {
  let saved = null
  try {
    saved = localStorage.getItem(MODE_KEY)
  } catch {}
  if (VALID.includes(saved)) return
  const next = clockMode()
  if (getMode() === next) return
  applyMode(next)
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

// Day or night, by the user's local clock (the unpinned default's authority).
// The almanac the Observatory's sky drew is gone with it; what refreshAutoTheme
// ever read from it was this pair of local-time thresholds — daytime paper from
// 08:00 until 18:30, night paper the rest of the day.
const LIGHT_START = 8 * 60 // 08:00
const LIGHT_END = 18 * 60 + 30 // 18:30

function clockMode() {
  const now = new Date()
  const m = now.getHours() * 60 + now.getMinutes()
  return m >= LIGHT_START && m < LIGHT_END ? 'light' : 'dark'
}

// Apply the saved/clock mode on boot. App.jsx's minute tick (refreshAutoTheme)
// takes over from here and keeps an unpinned account's paper current.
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
    // would stamp MODE_KEY on first boot and silently freeze the clock default
    // on whatever paper it happened to say that day.
    applyMode(clockMode())
  }
}
