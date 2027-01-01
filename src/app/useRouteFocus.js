// useRouteFocus(): after a route change, move focus to the new screen's
// <main id="main"> (so the keyboard and a screen reader land on the page
// they opened), unless the screen already put focus inside itself (an
// autofocused field). Screens load lazily, so it waits a few frames for the
// real screen (not the loading fallback) to mount. The first page of a visit
// is left alone: focus starts at the top, at the skip link. Scrolling is
// React Router's ScrollRestoration (top on a push, restored on Back).
//
// Back to a page (a POP: the back link's history pop, the browser's Back,
// Esc out of a flow) puts focus on the control that opened the page you are
// leaving, as a dialog does when it closes: the row "Blocked accounts" on
// Settings, not the top of Settings. Each history entry remembers the last
// control focused or pressed inside its <main> (a link or a button; never a
// text field, which would raise a phone's keyboard), described by what it is
// rather than by the node, which unmounts with the page: its tag, its href,
// its words and which of the matching ones it was. Coming back, that control
// takes focus once the screen has drawn it; if it is gone (the row was
// deleted, a section is collapsed) focus goes to <main> as before. A page
// opened from the shell's chrome (the sidebar, the tab bar, a toast: outside
// <main> and outside any sheet) has no opener on the page, so Back settles
// on <main>.
//
// A page is its path and its query: a group's page is /friends/groups?group=
// on the Groups screen. A query that changes in place (REPLACE: Trackers'
// ?group=checkin) is the same page, and focus stays where it is.
import { useEffect } from 'react'
import { useLocation, useNavigationType } from 'react-router-dom'

const MAX_FRAMES = 90 // about a second and a half
// After the screen is up, how long to look for the opener (rows that wait on
// a layout effect draw a frame or two later) before settling for <main>.
const OPENER_FRAMES = 20
const MAX_ENTRIES = 50

const CONTROL = 'a[href], button, summary, [role="button"], [role="link"], [role="tab"], [role="menuitem"]'

export function focusMain() {
  const main = typeof document !== 'undefined' ? document.getElementById('main') : null
  if (!main) return false
  const active = document.activeElement
  if (active && active !== document.body && main.contains(active)) return true
  main.focus({ preventScroll: true })
  return true
}

/* ---- the opener: what it was, and finding it again ----------------------- */

const wordsOf = (el) => String(el.getAttribute('aria-label') || el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 200)
const shown = (el) => !el.closest('[hidden], [inert], [aria-hidden="true"]') && el.getClientRects().length > 0

/**
 * A control inside `root`, described so it can be found again after the page
 * remounts: `{ tag, href, words, byHref, byWords }`, the last two being its
 * place among the shown controls with the same tag and href (and words).
 * Null for anything that isn't a control.
 */
export function describeControl(el, root) {
  if (!el || !root || el === root || !root.contains(el)) return null
  const tag = el.tagName.toLowerCase()
  const href = el.getAttribute('href')
  const words = wordsOf(el)
  const same = [...root.querySelectorAll(tag)].filter((x) => x.getAttribute('href') === href && shown(x))
  return {
    tag,
    href,
    words,
    byHref: Math.max(0, same.indexOf(el)),
    byWords: Math.max(0, same.filter((x) => wordsOf(x) === words).indexOf(el)),
  }
}

/**
 * The control a description names in `root`, or null: the same words first
 * (the n-th of them); a link whose words changed meanwhile (a count on its
 * row) by its href alone.
 */
export function findControl(desc, root) {
  if (!desc || !root) return null
  const same = [...root.querySelectorAll(desc.tag)].filter((x) => x.getAttribute('href') === desc.href && shown(x))
  const worded = same.filter((x) => wordsOf(x) === desc.words)
  if (worded.length) return worded[Math.min(desc.byWords, worded.length - 1)]
  if (desc.href != null && same.length) return same[Math.min(desc.byHref, same.length - 1)]
  return null
}

// Each history entry's opener (location.key → description), the entry on
// screen, and the last control used on it.
const openers = new Map()
let currentKey = null
let lastUsed = null // { key, desc }
let listening = false

function noteControl(e) {
  // Not while a new page is drawing ahead of the effect that names it (an
  // autofocused control there isn't the old page's): a new address under a
  // new history entry. The same entry with its query cleaned outside the
  // router (Settings strips Stripe's ?support= with replaceState, which keeps
  // the entry's state) is still the page the effect named.
  const entry = window.history.state?.key || 'default'
  if (window.location.pathname + window.location.search !== lastPage && entry !== currentKey) return
  const main = document.getElementById('main')
  const el = e.target?.closest?.(CONTROL)
  if (!main || !el) return
  if (!main.contains(el)) {
    // The shell's chrome: what it opens has no opener on this page. A sheet
    // or a dialog (portaled outside <main>) was opened from it, so its
    // controls leave the page's opener be.
    if (!el.closest('[data-overlay]')) lastUsed = { key: currentKey, desc: null }
    return
  }
  const desc = describeControl(el, main)
  if (desc) lastUsed = { key: currentKey, desc }
}

function listen() {
  if (listening || typeof document === 'undefined') return
  listening = true
  // Capture, so a click is noted before the navigation it starts; a click
  // too, since Safari doesn't focus a link or a button that is clicked.
  document.addEventListener('focusin', noteControl, true)
  document.addEventListener('click', noteControl, true)
}

function remember(key, desc) {
  openers.delete(key)
  openers.set(key, desc)
  if (openers.size > MAX_ENTRIES) openers.delete(openers.keys().next().value)
}

/* ---- the hook ------------------------------------------------------------- */

// The last page (path and query) a layout saw, and the focus move still owed (null, or
// `{ opener }`, the description to put focus back on). Both are kept across
// layouts (a move from the Shell to a flow remounts the layout) and across
// StrictMode's effect re-run (its cleanup cancels the frame loop; the re-run
// picks the owed move up again).
let lastPage = null
let owed = null

export function useRouteFocus() {
  const { pathname, search, key } = useLocation()
  const navigation = useNavigationType()

  useEffect(() => {
    listen()
    // Leaving an entry: keep the last control used on it.
    if (currentKey !== null && currentKey !== key && lastUsed?.key === currentKey) remember(currentKey, lastUsed.desc)
    currentKey = key
    const page = pathname + search
    if (lastPage === null) lastPage = page
    if (lastPage !== page) {
      const inPlace = navigation === 'REPLACE' && lastPage.split('?')[0] === pathname
      lastPage = page
      if (!inPlace) owed = { opener: navigation === 'POP' ? openers.get(key) || null : null }
    }
    if (!owed) return undefined
    let frame = 0
    let since = 0
    let raf = 0
    const tick = () => {
      const main = document.getElementById('main')
      const ready = main && main.getAttribute('data-screen') !== 'loading'
      if (ready && owed.opener) {
        const active = document.activeElement
        const settled = active && active !== document.body && active !== main && main.contains(active)
        const el = settled ? null : findControl(owed.opener, main)
        if (el) {
          owed = null
          el.focus()
          // A control that can't take focus now (natively disabled): <main>.
          if (document.activeElement !== el) focusMain()
          return
        }
        if (!settled && since++ < OPENER_FRAMES && frame++ <= MAX_FRAMES) {
          raf = requestAnimationFrame(tick)
          return
        }
      }
      if (ready || frame++ > MAX_FRAMES) {
        owed = null
        focusMain()
        return
      }
      raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [pathname, search, key, navigation])
}

export default useRouteFocus
