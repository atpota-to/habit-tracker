// Minimal theme controller. Two independent axes drive the palette:
//   • color mode   → data-theme-mode='light'|'dark' (follows the OS until pinned)
//   • color scheme → data-color-scheme='indigo'|… (the hue identity)
// Both are set on <html>, persisted to localStorage (fast pre-paint cache), and
// synced across devices via the preferences record. Components must read colors
// via the --color-* tokens in public/theme.css.

import { DEFAULT_SCHEME, SCHEME_IDS } from '../constants/schemes.js'
import { DEFAULT_UI_STYLE, UI_STYLE_IDS } from '../constants/uiStyles.js'

const MODE_KEY = 'tracker-color-mode'
const SCHEME_KEY = 'tracker-color-scheme'
const STYLE_KEY = 'tracker-ui-style'
const VALID = ['light', 'dark']

export function getMode() {
  const el = document.documentElement
  const current = el.getAttribute('data-theme-mode')
  if (VALID.includes(current)) return current
  return prefersLight() ? 'light' : 'dark'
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

// 3-way choice for Settings: 'system' follows the OS (no stored override).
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
    document.documentElement.setAttribute('data-theme-mode', prefersLight() ? 'light' : 'dark')
  } else {
    setMode(choice)
  }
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

function prefersLight() {
  return typeof window !== 'undefined' && window.matchMedia
    ? window.matchMedia('(prefers-color-scheme: light)').matches
    : false
}

// Apply the saved/OS mode on boot and keep following the OS until the user picks.
export function initTheme() {
  initScheme()
  initUiStyle()
  let saved = null
  try {
    saved = localStorage.getItem(MODE_KEY)
  } catch {}
  setMode(saved || (prefersLight() ? 'light' : 'dark'))

  if (!saved && window.matchMedia) {
    const mq = window.matchMedia('(prefers-color-scheme: light)')
    const onChange = (e) => {
      let stillUnset = null
      try {
        stillUnset = localStorage.getItem(MODE_KEY)
      } catch {}
      if (!stillUnset) document.documentElement.setAttribute('data-theme-mode', e.matches ? 'light' : 'dark')
    }
    try {
      mq.addEventListener('change', onChange)
    } catch {
      mq.addListener?.(onChange)
    }
  }
}
