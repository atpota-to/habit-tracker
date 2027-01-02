// The way back from a page under You (Notifications, Check-ins, Achievements,
// Blocked accounts, Private spaces, Invite friends, Delete account): it goes
// back to where the page was opened, and says where that is.
//
// These pages are reached from more than one place: Settings' rows open most
// of them, You's Badges opens Achievements, Home's bell and You's both open
// Notifications, and Achievements opens from the level-up toast on any page. app/nav.js#useBack prints one parent
// ("‹ Settings") whatever was behind the page, and a fixed word that pops
// somewhere else says one place and goes to another.
//
// So the links that open them say where they were opened from (`state.from`,
// a nav.js#YOU_PARENTS key, through the link components below; code that
// opens one asks nav.js#fromHere), and the page asks this hook:
//   - opened from a parent it names, and pushed by the app (nav.js#isPushed):
//     that parent's words ("‹ Home"), and Back pops to it;
//   - pushed from anywhere else (a toast on a tracker's page, a link that
//     doesn't say): "‹ Back", and Back pops to wherever that was;
//   - not pushed (a shared link, the visit's first page): the default
//     parent's words, and that parent takes the page's place, as every
//     other page's does (the back rule, app/nav.js).
// Back never leads somewhere the person wasn't (owner, 2027-01-01: Home's
// bell opened Notifications and "‹ You" then went to You).
//
// While a parent in another place is named, the page stays in that place:
// app/nav.js#placeOf keeps its tab lit.
//
// No JSX here (a .js module): the links are made with createElement.
import { createElement, forwardRef, useMemo } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { YOU_PARENTS, isPushed, useBack } from '../app/nav.js'

export { YOU_PARENTS }

function linkFrom(from, name) {
  const C = forwardRef(function FromLink({ state, ...props }, ref) {
    return createElement(Link, { ref, ...props, state: { ...(state || {}), from } })
  })
  C.displayName = name
  return C
}

/** A router Link (for `linkAs`) that tells the page it opens that it came from Home. */
export const FromHomeLink = linkFrom('home', 'FromHomeLink')
/** The same, from You. */
export const FromYouLink = linkFrom('you', 'FromYouLink')
/** The same, from the Settings page. */
export const FromSettingsLink = linkFrom('settings', 'FromSettingsLink')
/** The same, from Admin (D-69). */
export const FromAdminLink = linkFrom('admin', 'FromAdminLink')

/** The words of a way back that can't name where it goes. */
export const BACK_WORD = 'Back'

/**
 * Where a page's way back goes and whether it can say so, from the location:
 * `{ parent, pushed, named }`. Pure apart from its input, so it is the rule
 * check scripts can read. `location` is `{ key, state }`; `fallback` is a
 * YOU_PARENTS key.
 *   parent  the page named: the one that opened it, else the fallback
 *   pushed  the app pushed this page, so Back pops
 *   named   Back's words are the parent's; false when it pops to a page
 *           nobody named, and says only "Back"
 */
export function backParent(location, fallback = 'settings') {
  const from = location?.state?.from
  const known = typeof from === 'string' && Object.prototype.hasOwnProperty.call(YOU_PARENTS, from)
  const pushed = !!location?.key && isPushed(location)
  return { parent: YOU_PARENTS[known ? from : fallback] || YOU_PARENTS.settings, pushed, named: known || !pushed }
}

/**
 * PageHeader's `back` for a page under You: `{ label, href, linkAs, onClick,
 * plain? }`. `fallback` is the parent named when the page wasn't opened from
 * one ('settings', 'you' or 'admin').
 */
export function useYouBack(fallback = 'settings') {
  const location = useLocation()
  const { parent, named } = backParent(location, fallback)
  const back = useBack(parent.href, named ? parent.label : BACK_WORD)
  return useMemo(() => (named ? back : { ...back, plain: true }), [named, back])
}

export default useYouBack
