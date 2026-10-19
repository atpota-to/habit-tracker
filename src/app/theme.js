// The theme setting for the new UI: System, Light or Dark (spec 3.3a,
// architecture.md "Theme"). Framework-free; importing it touches nothing, so
// Node can import it too (scripts/design/check-tokens.mjs does, to check
// PAGE_COLORS against tokens.css).
//
//   resolveTheme(choice)  'system'|'light'|'dark' -> 'light'|'dark'
//   setTheme(choice)      apply it: data-theme on <html>, color-scheme, the
//                         theme-color meta, the cached choice ('ui-theme')
//   initTheme()           apply the cached choice (call once at boot)
//   onThemeChange(fn)     fn({ choice, resolved }) after every change
//   setChromeColor(token) the browser chrome (theme-color) follows another
//                         page token while a surface covers the page (the
//                         check-in's --checkin-page); null goes back to --page
//   PREPAINT_SCRIPT       the inline script for index.html: sets data-theme
//                         before first paint so there is no flash
//
// The synced source of truth is preferences.theme; this module only caches
// it on the device. While the choice is 'system' a matchMedia listener follows
// the OS setting; it is removed as soon as the choice is Light or Dark.

export const THEME_KEY = 'ui-theme'
export const THEME_CHOICES = ['system', 'light', 'dark']

// --page in src/ui/tokens.css, for the theme-color meta before the stylesheet
// has loaded (the pre-paint script). Written as rgb() because hex lives only in
// tokens.css; check-tokens.mjs fails if these drift from --page.
export const PAGE_COLORS = { light: 'rgb(255, 255, 255)', dark: 'rgb(19, 18, 24)' }

const DARK_QUERY = '(prefers-color-scheme: dark)'

const hasDom = () => typeof window !== 'undefined' && typeof document !== 'undefined'

function systemTheme() {
  if (!hasDom() || typeof window.matchMedia !== 'function') return 'light'
  return window.matchMedia(DARK_QUERY).matches ? 'dark' : 'light'
}

function normalise(choice) {
  return THEME_CHOICES.includes(choice) ? choice : 'system'
}

export function resolveTheme(choice) {
  const c = normalise(choice)
  return c === 'system' ? systemTheme() : c
}

function readChoice() {
  try {
    return normalise(window.localStorage.getItem(THEME_KEY))
  } catch {
    return 'system'
  }
}

function writeChoice(choice) {
  try {
    window.localStorage.setItem(THEME_KEY, choice)
  } catch {
    // Private mode or blocked storage: the choice still applies to this page.
  }
}

let current = null // null until the first setTheme/initTheme on this page
let mql = null
const listeners = new Set()

// The token the theme-color meta follows: --page, or a surface's page while
// one covers it (setChromeColor).
let chromeToken = null

function pageColor(resolved) {
  // Prefer the live token so the meta can never disagree with the page.
  const style = getComputedStyle(document.documentElement)
  if (chromeToken) {
    const surface = style.getPropertyValue(chromeToken).trim()
    if (surface) return surface
  }
  const live = style.getPropertyValue('--page').trim()
  return live || PAGE_COLORS[resolved]
}

function applyChrome(resolved) {
  let metas = document.querySelectorAll('meta[name="theme-color"]')
  if (!metas.length) {
    const meta = document.createElement('meta')
    meta.setAttribute('name', 'theme-color')
    document.head.appendChild(meta)
    metas = [meta]
  }
  const color = pageColor(resolved)
  for (const meta of metas) meta.setAttribute('content', color)
}

// Every theme-color meta follows the painted theme. index.html ships two,
// one per prefers-color-scheme (so a browser picks the right one before any
// script); once the theme is applied both carry the resolved page colour, so
// a pinned Light on a dark device (or the reverse) is right too, and the
// System listener below keeps them in step with the OS.
function apply(resolved) {
  const root = document.documentElement
  root.setAttribute('data-theme', resolved)
  root.style.colorScheme = resolved
  applyChrome(resolved)
}

/**
 * Point the browser chrome (every theme-color meta) at another page token
 * while a surface covers the page: FocusScreen's check-in sets
 * '--checkin-page' (the one dark page in Light) and clears it on unmount.
 * It follows theme changes meanwhile. `null` goes back to --page.
 */
export function setChromeColor(token) {
  chromeToken = token || null
  if (hasDom()) applyChrome(getResolvedTheme())
}

function emit() {
  const detail = { choice: getThemeChoice(), resolved: getResolvedTheme() }
  for (const fn of listeners) fn(detail)
}

function onSystemChange() {
  if (current !== 'system') return
  apply(systemTheme())
  emit()
}

function watchSystem(on) {
  if (!hasDom() || typeof window.matchMedia !== 'function') return
  if (on && !mql) {
    mql = window.matchMedia(DARK_QUERY)
    if (mql.addEventListener) mql.addEventListener('change', onSystemChange)
    else mql.addListener(onSystemChange)
  } else if (!on && mql) {
    if (mql.removeEventListener) mql.removeEventListener('change', onSystemChange)
    else mql.removeListener(onSystemChange)
    mql = null
  }
}

/** The applied choice (before any is applied: the cached one, or 'system'). */
export function getThemeChoice() {
  if (!hasDom()) return 'system'
  return current ?? readChoice()
}

/** What is painted now: 'light' or 'dark'. */
export function getResolvedTheme() {
  if (!hasDom()) return 'light'
  const attr = document.documentElement.getAttribute('data-theme')
  return attr === 'dark' || attr === 'light' ? attr : resolveTheme(getThemeChoice())
}

/**
 * Apply a choice. `persist: false` applies without caching it (the gallery's
 * ?theme= pin uses this so a screenshot never changes the saved choice).
 * Returns the resolved theme.
 */
export function setTheme(choice, { persist = true } = {}) {
  current = normalise(choice)
  if (!hasDom()) return resolveTheme(current)
  const resolved = resolveTheme(current)
  apply(resolved)
  watchSystem(current === 'system')
  if (persist) writeChoice(current)
  emit()
  return resolved
}

/** Apply the cached choice. Safe to call more than once. */
export function initTheme() {
  if (!hasDom()) return { choice: 'system', resolved: 'light' }
  const choice = readChoice()
  const resolved = setTheme(choice, { persist: false })
  return { choice, resolved }
}

/** Subscribe to changes; returns the unsubscribe function. */
export function onThemeChange(fn) {
  listeners.add(fn)
  return () => listeners.delete(fn)
}

// The inline script index.html carries (plan P2.11; keep the copy there
// identical: scripts/design/check-tokens.mjs compares them). It must stay
// tiny, dependency-free and identical in effect to initTheme(): read the
// cached choice, resolve 'system' through matchMedia, set data-theme and
// color-scheme on <html> and every theme-color meta, before first paint.
export const PREPAINT_SCRIPT = `(function(){var c;try{c=localStorage.getItem(${JSON.stringify(
  THEME_KEY,
)})}catch(e){}if(c!=='light'&&c!=='dark'){c=window.matchMedia&&window.matchMedia(${JSON.stringify(
  DARK_QUERY,
)}).matches?'dark':'light'}var r=document.documentElement;r.setAttribute('data-theme',c);r.style.colorScheme=c;var p=c==='dark'?${JSON.stringify(
  PAGE_COLORS.dark,
)}:${JSON.stringify(PAGE_COLORS.light)};var m=document.querySelectorAll('meta[name="theme-color"]');for(var i=0;i<m.length;i++)m[i].setAttribute('content',p)})();`
