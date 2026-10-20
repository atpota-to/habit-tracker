// The browser tab's (and a screen reader's) name for the page (WCAG 2.4.2).
//
// useHeadingTitle(): the one mechanism, run by the three layouts (the app's
// shell, FocusLayout, PublicLayout). The tab reads "<the screen's h1> ·
// [App name]" ("Settings · [App name]", "History, Run · [App name]"), and
// follows the h1 as it changes (a tracker's name arriving, a step of a flow).
// The h1 is the one in <main id="main">, read as a screen reader hears it:
// its aria-label, else its words with aria-hidden parts left out (hidden
// text kept). No h1 yet (a screen still loading): the app's name alone.
//
// useDocumentTitle(title): a screen that names itself wins over its h1 for
// as long as it is up: a public page ("Mira Okafor · [App name]"), sign-in,
// first run, a screen whose h1 doesn't say where you are. A falsy title
// claims nothing, so a page that only names itself signed out passes null
// signed in. When it goes, the newest claim left wins, else the h1 again.
import { useEffect } from 'react'
import { APP_NAME } from '../constants/app.js'

const claims = [] // the titles screens set, newest last
let followers = 0 // layouts following the h1

/** The words of an h1 as a reader hears them, spaces collapsed. */
export function headingWords(el) {
  if (!el) return ''
  const label = el.getAttribute?.('aria-label')
  if (label && label.trim()) return label.replace(/\s+/g, ' ').trim()
  const parts = []
  const walk = (n) => {
    for (const c of n.childNodes || []) {
      if (c.nodeType === 3) parts.push(c.data)
      else if (c.nodeType === 1 && c.getAttribute?.('aria-hidden') !== 'true') walk(c)
    }
  }
  walk(el)
  return parts.join('').replace(/\s+/g, ' ').trim()
}

/** "Settings · [App name]" from the h1's words; the name alone without any. */
export function titleFor(words) {
  const w = String(words || '').trim()
  return w ? `${w} · ${APP_NAME}` : APP_NAME
}

function headingTitle() {
  const main = document.getElementById('main')
  return titleFor(headingWords(main?.querySelector('h1')))
}

function show() {
  if (typeof document === 'undefined') return
  let next = null
  if (claims.length) next = claims[claims.length - 1].title
  else if (followers > 0) next = headingTitle()
  if (next != null && document.title !== next) document.title = next
}

export function useDocumentTitle(title) {
  useEffect(() => {
    if (typeof document === 'undefined' || !title) return undefined
    const claim = { title, before: document.title }
    claims.push(claim)
    show()
    return () => {
      const i = claims.indexOf(claim)
      if (i >= 0) claims.splice(i, 1)
      // Nothing else names the page (no layout follows its h1): the title
      // before this one comes back.
      if (!claims.length && followers === 0) document.title = claim.before
      else show()
    }
  }, [title])
}

/** The layouts' half: the tab follows the screen's h1 while nothing claims it. */
export function useHeadingTitle() {
  useEffect(() => {
    if (typeof document === 'undefined') return undefined
    followers++
    show()
    // Any change in the page may be the h1's: a new screen, its words
    // arriving. Reading it is cheap, and the title is written only when it
    // differs.
    const observer = typeof MutationObserver === 'function' ? new MutationObserver(show) : null
    observer?.observe(document.body, { childList: true, subtree: true, characterData: true })
    return () => {
      observer?.disconnect()
      followers--
      if (!claims.length && followers === 0) document.title = APP_NAME
      else show()
    }
  }, [])
}

export default useDocumentTitle
