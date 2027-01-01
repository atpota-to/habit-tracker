// Page transitions (spec §3.5 "Motion"): which way a route change moves.
// Pure: it reads the two paths and how the router got from one to the other.
// app/viewTransitions.js runs it for every navigation and draws the answer
// with the View Transitions API; src/ui/base.css holds the motion itself.
//
//   forward       a page further in (a tracker from Trackers, Settings from
//                 You): it slides in over the last one
//   back          Back, or up to a page above this one: the reverse
//   tab           another place's own page (the tab bar, the sidebar): a
//                 quick crossfade, never a slide
//   present       into a flow (New tracker, a check-in): it rises over the page
//   dismiss       out of a flow: it falls away, the page is under it
//   step-forward  New tracker's next step: the step slides, the bar and the
//   step-back     foot stay (the screens with steps in state call
//                 viewTransitions.js#stepTransition themselves)
//   swap          one screen's other view, at another path (a profile's
//                 three views, Trackers' List, Board and Insights, a tracker's settings
//                 sections): a quick crossfade in place, as a tab's (owner,
//                 2026-12-29: these used to change in one frame)
//   null          the same path: a search or a query change. No transition:
//                 the screen moves its own parts.
import { HOME_PATH, TRACKERS_PATH, BOARD_PATH, LIST_PATH, INSIGHTS_PATH, FRIENDS_PATH, YOU_PATH, NEW_TRACKER_PATH, flowOf, tabForPath } from './nav.js'
import { parseRecordRoute } from '../utils/permalinks.js'

/** The four places' own pages (ui/shell/navIcons.jsx#DESTINATIONS); Trackers' is its board. */
export const PLACE_PATHS = [HOME_PATH, TRACKERS_PATH, FRIENDS_PATH, YOU_PATH]

// Trackers is one screen with three views, each at its own path (the list,
// the board, and Insights, D-50): all are the place's page, so the list is
// reached as the board is (a tab change from another place, back from deeper
// in Trackers).
const TRACKERS_VIEWS = [LIST_PATH, BOARD_PATH, INSIGHTS_PATH]
const isPlacePage = (p) => PLACE_PATHS.includes(p) || TRACKERS_VIEWS.includes(p)

/**
 * New tracker's steps in order, by the path after /trackers/new
 * (utils/trackerForm.js#STEPS, then ONE_PAGE; check-shell asserts the two
 * agree). Kept here so the boot bundle doesn't load the form's models.
 */
export const NEW_TRACKER_STEPS = ['', 'details', 'goal', 'who', 'all']

const norm = (p) => `/${String(p || '').split(/[?#]/)[0].replace(/^\/+|\/+$/g, '')}`

function newTrackerStep(p) {
  if (p !== NEW_TRACKER_PATH && !p.startsWith(`${NEW_TRACKER_PATH}/`)) return -1
  return NEW_TRACKER_STEPS.indexOf(p.slice(NEW_TRACKER_PATH.length + 1))
}

// A profile's three views (Trackers, Check-ins, Badges) are one screen; its
// people lists are pages of their own.
const VIEWS = new Set([null, 'trackers', 'check-ins', 'checkins', 'activity', 'badges'])
function profileView(p) {
  const rr = parseRecordRoute(p)
  return rr?.kind === 'profile' && VIEWS.has(rr.tab) ? rr.actor : null
}

function settingsOf(p) {
  const rr = parseRecordRoute(p)
  return rr?.kind === 'record-edit' ? `${rr.space ? `${rr.space.authority}/${rr.space.skey}/` : ''}${rr.actor}/${rr.nsid}/${rr.rkey}` : null
}

/** Do two paths draw one screen (so nothing slides between them: its views crossfade)? */
export function sameScreen(from, to) {
  const a = norm(from)
  const b = norm(to)
  if (a === b) return true
  if (TRACKERS_VIEWS.includes(a) && TRACKERS_VIEWS.includes(b)) return true
  const pa = profileView(a)
  if (pa && pa === profileView(b)) return true
  const sa = settingsOf(a)
  return !!sa && sa === settingsOf(b)
}

/**
 * The transition from one path to another: a kind above, or null for none.
 *   action  the router's history action: 'PUSH' | 'REPLACE' | 'POP'
 *   me      your DID or { did, handle }, so your own profile and trackers
 *           belong to You and Trackers (nav.js#tabForPath)
 *   place   the place the page being left is shown in, where that isn't its
 *           address's (nav.js#placeOf: Notifications opened from Home's bell
 *           is Home's, so the Home tab pressed there goes back up)
 */
export function transitionFor(from, to, { action = 'PUSH', me, place } = {}) {
  if (from == null || to == null) return null
  const a = norm(from)
  const b = norm(to)
  if (a === b) return null
  if (sameScreen(a, b)) return 'swap'

  // A flow covers the places: into one rises, out of one falls away. One
  // flow to another (a check-in to its summary) is a page further in.
  const inFlow = !!flowOf(a)
  const toFlow = !!flowOf(b)
  const sa = newTrackerStep(a)
  const sb = newTrackerStep(b)
  if (sa >= 0 && sb >= 0) return sb > sa ? 'step-forward' : 'step-back'
  if (!inFlow && toFlow) return 'present'
  if (inFlow && !toFlow) return 'dismiss'

  // A place's own page: from another place it is a tab change; from deeper
  // in the same place it goes back up (a tab tapped twice).
  if (isPlacePage(b)) {
    const here = place || tabForPath(a, me)
    if (here !== tabForPath(b, me)) return 'tab'
    return 'back'
  }
  if (action === 'POP') return 'back'
  // Up to a page this one sits under (a tracker's history to the tracker).
  if (a.startsWith(`${b}/`)) return 'back'
  return 'forward'
}
