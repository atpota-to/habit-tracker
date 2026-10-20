// The way back from a page under You (Blocked accounts, Private spaces,
// Invite friends, Achievements) that names where it really goes.
//
// app/nav.js#useBack prints one parent ("‹ Settings") and, on a plain click,
// pops history when the app pushed the page. These pages are reached from
// more than one place: You's rows open Blocked, Private spaces and Invite
// friends as well as Settings' do, and Achievements opens from You and from
// the level-up toast on any page. A fixed "‹ Settings" that pops back to You
// says one place and goes to another.
//
// So the links that open them say where they were opened from (`state.from`,
// through the link components below), and the page asks this hook:
//   - opened from a parent it names (and pushed by the app, nav.js#isPushed):
//     that parent's words, and Back pops to it (useBack's behaviour);
//   - otherwise (a toast, a shared link, a reload): the default parent's
//     words, as a plain link up to it, so "‹ You" always lands on You.
//
// No JSX here (a .js module): the links are made with createElement.
import { createElement, forwardRef, useMemo } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { SETTINGS_PATH, YOU_PATH, isPushed, useBack } from '../app/nav.js'

/** The parents a page under You can name: their address and their word. */
export const YOU_PARENTS = {
  you: { href: YOU_PATH, label: 'You' },
  settings: { href: SETTINGS_PATH, label: 'Settings' },
}

function linkFrom(from, name) {
  const C = forwardRef(function FromLink({ state, ...props }, ref) {
    return createElement(Link, { ref, ...props, state: { ...(state || {}), from } })
  })
  C.displayName = name
  return C
}

/** A router Link (for `linkAs`) that tells the page it opens that it came from You. */
export const FromYouLink = linkFrom('you', 'FromYouLink')
/** The same, from the Settings page. */
export const FromSettingsLink = linkFrom('settings', 'FromSettingsLink')

/**
 * Which parent a page names, from the location: `{ parent, pushed }`. Pure
 * apart from its input, so it is the rule check scripts can read.
 * `location` is `{ key, state }`; `fallback` is a YOU_PARENTS key.
 */
export function backParent(location, fallback = 'settings') {
  const from = location?.state?.from
  const known = Object.prototype.hasOwnProperty.call(YOU_PARENTS, from)
  const pushed = known && !!location?.key && isPushed(location)
  return { parent: YOU_PARENTS[known ? from : fallback] || YOU_PARENTS.settings, pushed }
}

/**
 * PageHeader's `back` for a page under You: `{ label, href, linkAs, onClick? }`.
 * `fallback` is the parent named when the page wasn't opened from one
 * ('settings' or 'you').
 */
export function useYouBack(fallback = 'settings') {
  const location = useLocation()
  const { parent, pushed } = backParent(location, fallback)
  const popBack = useBack(parent.href, parent.label)
  return useMemo(() => (pushed ? popBack : { label: parent.label, href: parent.href, linkAs: Link }), [pushed, popBack, parent])
}

export default useYouBack
