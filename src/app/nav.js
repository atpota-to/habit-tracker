// Navigation helpers for the new routes (architecture.md "Routing and
// navigation"; the replacements for the legacy `state/uiStore.js` open*
// helpers, data-map §8).
//
// Two halves:
//   - paths (pure): what a link's href is. `trackerPath(uri)`,
//     `checkinPath(id)`, `profilePath(did)`, `activityPath(did, rkey)`,
//     `challengePath(uri)` and friends (an area's page is its folder's
//     permalink, utils/areas.js#areaPath); `recordKind(nsid)` and
//     `tabForPath(pathname, { did, handle })` for the route table and the shell;
//     `placeOf(location, me)`, the place a page is shown in, which is the
//     page that opened it for a page under You (`YOU_PARENTS`, `openerOf`);
//     `publicPageOf(pathname)`, the addresses a visitor who is not signed in
//     can read (P6.19, D-22).
//   - movers: open* functions any code can call (a store callback, a toast
//     action), through the navigate() RouterBridge registers in
//     state/router.js (`openArea(folder)`: an area's page, P8.4);
//     `goBack(fallback)` and the `useBack(fallback)` hook
//     for the way out of a sub-page, `useLeaveRecord(uri, fallback)` for the
//     way out of a record being deleted, and `usePublicBack(parent)` for a
//     public page signed out.
//
// The back rule (was hooks/useClosePage): go back in history when the app
// pushed this page (`isPushed`: React Router gives the first entry of a visit
// the key 'default'), else REPLACE with the parent, so a page opened cold
// from a shared link still leads into the app rather than out of it. That
// replace carries `state.firstOfVisit`, so the parent is still the visit's
// first page and its own Back follows the same rule instead of popping out.

import { useCallback, useEffect, useMemo, useRef } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { getLocation, getNavigator, getTrail } from '../state/router.js'
import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'
import { SUBSTRATE_ORDER } from '../constants/kinds.js'
import { parseRecordRoute, recordPathForUri, splitAtUri } from '../utils/permalinks.js'
import { isAtUri } from '../utils/spaceUri.js'
import { profileTab } from '../utils/friendsProfile.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { APP_NAME, returnPathFor } from '../screens/auth/authWords.js'
import { areaPath } from '../utils/areas.js'
import { CONTACT_PATH, PRIVACY_PATH, TERMS_PATH } from '../constants/legal.js'

/* ==========================================================================
   Paths
   ========================================================================== */

// The legal pages' one segment each (/privacy, /terms, /contact); publicPageOf
// compares them as the router does, in any case and escaped.
const LEGAL_PAGES = new Set([PRIVACY_PATH, TERMS_PATH, CONTACT_PATH].map((p) => p.slice(1)))

const TRACKER_NSIDS = new Set(SUBSTRATE_ORDER.map((s) => C[s]).filter(Boolean))

/**
 * What a record collection opens as: 'tracker' (the six tracker lexicons),
 * 'challenge', 'entry' (one logged entry: the activity screen), 'folder'
 * (an area: its page, D-27; the UI says Area, the code keeps folder), or
 * null.
 */
export function recordKind(nsid) {
  if (TRACKER_NSIDS.has(nsid)) return 'tracker'
  if (nsid === C.challenge) return 'challenge'
  if (nsid === C.entry) return 'entry'
  if (nsid === C.folder) return 'folder'
  return null
}

const enc = encodeURIComponent

export const HOME_PATH = '/'
/** Trackers, the board: every tracker as a tile. */
export const BOARD_PATH = '/trackers/board'
/**
 * Trackers, the list: the place's other view, and the only one that draws
 * archived trackers and where areas are made.
 */
export const LIST_PATH = '/trackers'
/**
 * The Trackers place's own page, where its tab, the sidebar and every plain
 * way to Trackers go: the board (D-39; it was the list). Both views keep the
 * address they had.
 */
export const TRACKERS_PATH = BOARD_PATH
/**
 * Trackers, Insights: the place's third view (D-49), what changed and how
 * your trackers sit beside each other. Only ever your own.
 */
export const INSIGHTS_PATH = '/trackers/insights'
/**
 * Insights narrowed or opened on something: `scope` ('area:<rkey>',
 * 'checkin:<id>', 'private'), `period` ('week' | 'month' | 'year'), `a` and
 * `b` the two trackers Seen together compares (their rkeys).
 */
export function insightsPath({ scope, period, a, b } = {}) {
  const q = new URLSearchParams()
  if (scope) q.set('scope', scope)
  if (period) q.set('period', period)
  if (a) q.set('a', a)
  if (b) q.set('b', b)
  const qs = q.toString()
  return qs ? `${INSIGHTS_PATH}?${qs}` : INSIGHTS_PATH
}
/** One custom board on the board view (`?board=<rkey>`). */
export const boardPath = (rkey) => (rkey ? `${BOARD_PATH}?board=${enc(rkey)}` : BOARD_PATH)
/** The list grouped by area (D-13, D-27): where an area's page goes back to. */
export const AREAS_PATH = `${LIST_PATH}?group=folder`
export const NEW_TRACKER_PATH = '/trackers/new'
export const FRIENDS_PATH = '/friends'
export const GROUPS_PATH = '/friends/groups'
export const YOU_PATH = '/profile'
export const CHECKINS_PATH = '/check-ins'
export const SETTINGS_PATH = '/settings'

/** A tracker's page (its permalink, public or space form); `suffix` 'history' | 'log' | 'edit'. */
export function trackerPath(uri, suffix) {
  return recordPathForUri(uri, suffix) || TRACKERS_PATH
}
/** A tracker's settings, optionally one section (`…/edit/:section`). */
export function trackerSettingsPath(uri, section) {
  return trackerPath(uri, section ? `edit/${enc(section)}` : 'edit')
}
/** A tracker's history. */
export function trackerHistoryPath(uri) {
  return trackerPath(uri, 'history')
}
/** A check-in in progress (FocusLayout). */
export function checkinPath(id) {
  return `/check-in/${enc(id)}`
}
/** A check-in's summary. */
export function checkinDonePath(id) {
  return `/check-in/${enc(id)}/done`
}
/** A check-in's setup (`new` creates one). */
export function checkinSetupPath(id) {
  return `${CHECKINS_PATH}/${enc(id)}`
}
/**
 * Someone's profile; `tab` is 'check-ins' | 'badges' (none is Trackers,
 * utils/friendsProfile.js#PROFILE_TABS) or a people list, 'followers' | 'following'.
 */
export function profilePath(actor, tab) {
  if (!actor) return YOU_PATH
  return `/profile/${enc(actor)}${tab ? `/${enc(tab)}` : ''}`
}
/** One logged entry with its thread: (did, rkey) or the entry's at-uri. */
export function activityPath(didOrUri, rkey) {
  if (isAtUri(didOrUri)) {
    const p = splitAtUri(didOrUri)
    if (!p) return FRIENDS_PATH
    // An entry in a space keeps its permalink form (the activity screen reads it there).
    if (p.space) return recordPathForUri(didOrUri)
    return `/activity/${enc(p.did)}/${enc(p.rkey)}`
  }
  if (!didOrUri || !rkey) return FRIENDS_PATH
  return `/activity/${enc(didOrUri)}/${enc(rkey)}`
}
/** A group's own page: the Groups screen with `?group=<space uri>`. */
export function groupPagePath(uri) {
  return uri ? `${GROUPS_PATH}?group=${encodeURIComponent(uri)}` : GROUPS_PATH
}
/** A challenge: `/challenge/:did/:rkey`, or its space permalink. */
export function challengePath(uri) {
  const p = splitAtUri(uri)
  if (!p) return GROUPS_PATH
  if (p.space) return recordPathForUri(uri)
  return `/challenge/${enc(p.did)}/${enc(p.rkey)}`
}

/**
 * Where a record permalink goes (app/RecordRoute.jsx):
 *   { screen: 'Tracker', props: { suffix } }    a tracker; suffix null | 'history' | 'log'
 *   { screen: 'TrackerSettings', props: { section } }   …/edit[/:section]
 *   { screen: 'Challenge' } | { screen: 'Activity' }     a challenge, an entry
 *   { screen: 'Area' }                          a folder: an area's page (D-27);
 *                                               the screen sends someone else's
 *                                               to their profile
 *   { screen: 'NotFound' }                      anything else, or an unknown suffix
 *                                               (a folder's /edit, /history…), and
 *                                               a folder in the /space/… form (a
 *                                               group's descriptor, or one kept in a
 *                                               space: never an area)
 */
export function recordTarget(pathname) {
  const rr = parseRecordRoute(pathname)
  if (!rr || rr.kind === 'profile') return { screen: 'NotFound' }
  const kind = recordKind(rr.nsid)
  const plain = rr.kind === 'record' && !rr.suffix
  if (kind === 'folder') return plain && !rr.space ? { screen: 'Area' } : { screen: 'NotFound' }
  if (kind === 'challenge' && plain) return { screen: 'Challenge' }
  if (kind === 'entry' && plain) return { screen: 'Activity' }
  if (kind === 'tracker') {
    if (rr.kind === 'record-edit') return { screen: 'TrackerSettings', props: { section: rr.section } }
    if (!rr.suffix || rr.suffix === 'history' || rr.suffix === 'log') return { screen: 'Tracker', props: { suffix: rr.suffix } }
  }
  return { screen: 'NotFound' }
}

// A path segment as the router reads it ('did%3Aplc%3Amira' is the DID), or
// null for a malformed escape ('%E0%A4%A').
function decodeSeg(seg) {
  try {
    return decodeURIComponent(seg)
  } catch {
    return null
  }
}

/**
 * The screen a visitor who is not signed in reads at an address (P6.19,
 * D-22), or null when the address isn't public and keeps the signed-out
 * gate's own page (app/gate.js#signedOutView: the landing, Create an
 * account, else the sign-in at that address). Everything these draw is
 * already public on the network: read from the owner's PDS and the AppView.
 *
 *   'profile'    /profile/:actor (a DID, encoded or not, or a handle, '@'
 *                optional; not 'edit', your own profile's editor), and
 *                /profile/:actor/:tab for a tab the profile knows
 *                (utils/friendsProfile.js#profileTab: its three views, its
 *                two people lists and the older names)
 *   'tracker'    a tracker's permalink, plain or /history
 *   'challenge'  /challenge/:did/:rkey, or a challenge's record permalink
 *   'activity'   /activity/:did/:rkey, or an entry's record permalink
 *   'legal'      /privacy, /terms and /contact (constants/legal.js)
 *   null         /profile and /profile/edit (in any case: the router's
 *                match is), a tracker's /log (it opens the log sheet) and
 *                /edit[/:section], an area (a folder: D-22, D-27 keep it
 *                behind the sign-in), the /space/… form (a space read
 *                needs a session), any other lexicon, an unknown tab or
 *                suffix, an empty segment inside the path or a malformed
 *                escape in one, and every other route
 *
 * Mirrors the route table (app/routes.jsx) and recordTarget, so it names the
 * screen the router would draw. A trailing slash, the query and the hash
 * don't change the answer.
 */
export function publicPageOf(pathname) {
  const path = String(pathname || '').split(/[?#]/)[0]
  // One leading slash and any trailing ones, as the router reads them; an
  // empty segment inside (`/profile//x`, `//profile/x`) matches no route
  // there, and a malformed escape names nobody: neither is a public page.
  const segs = path.replace(/^\//, '').replace(/\/+$/, '').split('/')
  if (segs.some((seg) => !seg)) return null
  const words = segs.map(decodeSeg)
  if (words.includes(null)) return null
  const [first] = segs
  if (segs.length === 1 && LEGAL_PAGES.has(words[0].toLowerCase())) return 'legal'
  if (first === 'challenge' || first === 'activity') return segs.length === 3 ? first : null
  if (first !== 'profile' || segs.length < 2) return null
  // The router matches `profile/edit` in any case, escaped or not (`/profile/%45dit`).
  if (segs.length === 2) return words[1].toLowerCase() === 'edit' ? null : 'profile'
  if (segs.length === 3) return profileTab(words[2]) ? 'profile' : null
  let target
  try {
    target = recordTarget(`/${segs.join('/')}`)
  } catch {
    return null
  }
  if (target.screen === 'Tracker') return target.props?.suffix === 'log' ? null : 'tracker'
  if (target.screen === 'Challenge') return 'challenge'
  if (target.screen === 'Activity') return 'activity'
  return null
}

/** Is a URL's actor (a DID or a handle, '@' optional) the signed-in account? */
export function isMe(actor, me) {
  if (!actor || !me) return false
  const { did, handle } = typeof me === 'string' ? { did: me } : me
  if (did && actor === did) return true
  const norm = (h) => String(h || '').replace(/^@/, '').toLowerCase()
  return !!handle && norm(actor) === norm(handle)
}

/**
 * Which of the four places a path belongs to: 'home' | 'trackers' |
 * 'friends' | 'you', or null (a flow, or nowhere). `me` (your DID, or
 * `{ did, handle }`) tells your own profile and trackers (You, Trackers)
 * from someone else's (Friends), whether the link names you by DID or by
 * handle.
 */
export function tabForPath(pathname, me) {
  const myDid = typeof me === 'string' ? me : me?.did
  const p = `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}`
  if (p === '/') return 'home'
  const first = p.split('/')[1]
  if (first === 'trackers') return p.startsWith(NEW_TRACKER_PATH) ? null : 'trackers'
  if (first === 'check-in') return null
  if (first === 'friends' || first === 'challenge' || first === 'activity') return 'friends'
  if (first === 'check-ins' || first === 'settings' || first === 'notifications' || first === 'achievements' || first === 'leaderboard') {
    return 'you'
  }
  if (first === 'space') {
    const rr = parseRecordRoute(p)
    const kind = rr && recordKind(rr.nsid)
    if (kind === 'challenge' || kind === 'entry') return 'friends'
    // Another member's tracker in a group is a friend's, as on a profile.
    return !myDid || !rr || isMe(rr.actor, me) ? 'trackers' : 'friends'
  }
  if (first === 'profile') {
    if (p === YOU_PATH || p === '/profile/edit') return 'you'
    const rr = parseRecordRoute(p)
    // No record: your profile's editor (the router matches it in any case),
    // or an actor that doesn't decode, someone's profile that can't be found.
    if (!rr) return decodeSeg(p.split('/')[2]) == null ? 'friends' : 'you'
    if (rr.kind === 'profile') return isMe(rr.actor, me) ? 'you' : 'friends'
    const kind = recordKind(rr.nsid)
    if (kind === 'challenge' || kind === 'entry') return 'friends'
    if (kind === 'tracker' || kind === 'folder') return !myDid || isMe(rr.actor, me) ? 'trackers' : 'friends'
    return null
  }
  return null
}

/**
 * The pages a page under You can be opened from and name on its way back:
 * their address and their word. The link that opens the page says which
 * (location state `from`, a key here: hooks/useYouBack.js).
 */
export const YOU_PARENTS = Object.freeze({
  home: Object.freeze({ href: HOME_PATH, label: 'Home' }),
  you: Object.freeze({ href: YOU_PATH, label: 'You' }),
  settings: Object.freeze({ href: SETTINGS_PATH, label: 'Settings' }),
})

/**
 * The page that opened this one, as a YOU_PARENTS key: what the link said
 * (`state.from`), while the app pushed the page (isPushed), so that page is
 * still the one behind it. Null for anything else: a toast, a shared link,
 * a word that names no parent.
 */
export function openerOf(location) {
  const from = location?.state?.from
  if (typeof from !== 'string' || !Object.prototype.hasOwnProperty.call(YOU_PARENTS, from)) return null
  return location?.key && isPushed(location) ? from : null
}

/**
 * The place a page is shown in (the tab that is lit): its address's
 * (tabForPath), except a page under You that another place's page opened,
 * which stays in that place. Notifications opened from Home's bell is Home's
 * until you go back: the Home tab stays lit and Back returns there. Opened
 * cold, or from anywhere that didn't say, it is You's.
 */
export function placeOf(location, me) {
  const place = tabForPath(location?.pathname, me)
  if (place !== 'you') return place
  const from = openerOf(location)
  return from ? tabForPath(YOU_PARENTS[from].href, me) : place
}

/**
 * Which flow a path is, of the ones FocusLayout draws (routes.jsx
 * FOCUS_ROUTES): 'checkin' (a check-in), 'summary' (its summary), 'form'
 * (New tracker, a new challenge or group), or null. The boot screen takes
 * its shape from it before the route mounts, so a flow never boots inside
 * the tabs.
 */
export function flowOf(pathname) {
  const p = `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}`
  if (/^\/check-in\/[^/]+$/.test(p)) return 'checkin'
  if (/^\/check-in\/[^/]+\/done$/.test(p)) return 'summary'
  if (p === NEW_TRACKER_PATH || p.startsWith(`${NEW_TRACKER_PATH}/`)) return 'form'
  if (p === NEW_CHALLENGE_PATH || p === NEW_GROUP_PATH) return 'form'
  return null
}

/* ==========================================================================
   Movers
   ========================================================================== */

/** Navigate anywhere from any code. Returns false before the router is up. */
export function go(path, { replace = false, state } = {}) {
  const nav = getNavigator()
  if (!nav || !path) return false
  nav(path, { replace, state })
  return true
}

export const openHome = () => go(HOME_PATH)
export const openTrackers = () => go(TRACKERS_PATH)
export const openBoard = () => go(BOARD_PATH)
export const openList = () => go(LIST_PATH)
export const openCreate = () => go(NEW_TRACKER_PATH)
export const openFriends = () => go(FRIENDS_PATH)
export const openGroups = () => go(GROUPS_PATH)
export const NEW_CHALLENGE_PATH = '/friends/groups/new'
export const openNewChallenge = () => go(NEW_CHALLENGE_PATH)
export const NEW_GROUP_PATH = '/friends/groups/new-group'
export const openNewGroup = () => go(NEW_GROUP_PATH)
export const openYou = () => go(YOU_PATH)
export const openCheckins = () => go(CHECKINS_PATH, { state: fromHere() })
export const openSettings = () => go(SETTINGS_PATH)
export const SPACES_PATH = '/settings/spaces'
export const openSpaces = () => go(SPACES_PATH, { state: fromHere() })
export const INVITES_PATH = '/settings/invites'
export const openInvites = () => go(INVITES_PATH, { state: fromHere() })
export const DELETE_ACCOUNT_PATH = '/settings/delete-account'
export const NOTIFICATIONS_PATH = '/notifications'
export const ACHIEVEMENTS_PATH = '/achievements'

/**
 * The location state a page under You is opened with from code (a toast's
 * action): the page it is opened from, when that is one it can name
 * (YOU_PARENTS), so its way back says "Home" from Home as a link's does.
 */
export function fromHere(location = getLocation()) {
  if (!location?.pathname) return undefined
  const here = `/${String(location.pathname).replace(/^\/+|\/+$/g, '')}`
  const key = Object.keys(YOU_PARENTS).find((k) => YOU_PARENTS[k].href === here)
  return key ? { from: key } : undefined
}

export const openNotifications = () => go(NOTIFICATIONS_PATH, { state: fromHere() })
export const openAchievements = () => go(ACHIEVEMENTS_PATH, { state: fromHere() })
export const openLeaderboard = () => go('/leaderboard')
export const openEditProfile = () => go('/profile/edit')
export const openBlockedAccounts = () => go('/settings/blocked', { state: fromHere() })

/**
 * An area's page (its folder's permalink, P8.4), from the folder or its
 * at-uri; Trackers grouped by area for anything that isn't an area.
 * `replace` swaps the current page for it.
 */
export function openArea(folderOrUri, { replace = false } = {}) {
  return go(areaPath(folderOrUri) || AREAS_PATH, { replace })
}

/** A tracker's page. `replace` swaps the current page for it (a duplicate opened from settings). */
export function openTracker(uri, { replace = false, suffix } = {}) {
  return go(trackerPath(uri, suffix), { replace })
}
export function openTrackerSettings(uri, section) {
  return go(trackerSettingsPath(uri, section))
}
export function openTrackerHistory(uri) {
  return go(trackerHistoryPath(uri))
}
export function openCheckin(id, { replace = false } = {}) {
  return go(checkinPath(id), { replace })
}
export function openCheckinDone(id, { replace = true } = {}) {
  return go(checkinDonePath(id), { replace })
}
export function openCheckinSetup(id = 'new') {
  return go(checkinSetupPath(id))
}
/** Someone's profile. `hint` ({ handle, displayName, avatar }) rides history state so a header can paint at once. */
export function openProfile(did, { tab, hint } = {}) {
  return go(profilePath(did, tab), { state: hint ? { hint } : undefined })
}
/** One logged entry: (did, rkey) or the entry's at-uri. `item` (the feed row) rides history state. */
export function openActivity(didOrUri, rkey, { item } = {}) {
  const path = isAtUri(didOrUri) ? activityPath(didOrUri) : activityPath(didOrUri, rkey)
  return go(path, { state: item ? { hint: { item } } : undefined })
}
export function openChallenge(uri) {
  return go(challengePath(uri))
}

// The legacy names kept code and the next screens may reach for (data-map §8).
export const openDetail = openTracker
export const openHistory = openTrackerHistory
export const openChallengeDetail = openChallenge
export function openUserProfile(did, actor = null, tab = null) {
  return openProfile(did, { tab, hint: actor || undefined })
}

/**
 * Did the app push this location, so Back can pop it? Not the first entry of
 * a visit (React Router keys it 'default'), and not the parent a cold Back
 * put in its place: that replace gets a fresh key, so it carries
 * `state.firstOfVisit` instead (FIRST_OF_VISIT). Every "pushed?" test in
 * the app goes through here, the flows' own included (create/NewTracker,
 * groups/NewGroup and groups/NewChallenge).
 */
export function isPushed(location) {
  return !!location && location.key !== 'default' && !location.state?.firstOfVisit
}

/** The location state a cold Back's replace carries: the parent is still the visit's first page. */
export const FIRST_OF_VISIT = Object.freeze({ firstOfVisit: true })

/** Did the app push the current page (so Back can pop it)? */
export function canGoBack(location = getLocation()) {
  return isPushed(location)
}

/** Leave the page: back when the app pushed it, else replace with `fallback`. */
export function goBack(fallback = HOME_PATH) {
  const nav = getNavigator()
  if (!nav) return false
  if (canGoBack()) nav(-1)
  else nav(fallback, { replace: true, state: FIRST_OF_VISIT })
  return true
}
export const closeSheet = goBack

/** goBack as a stable callback for a component (the old useClosePage). */
export function useGoBack(fallback = HOME_PATH) {
  const navigate = useNavigate()
  const location = useLocation()
  const ref = useRef(null)
  ref.current = { navigate, pushed: isPushed(location), fallback }
  return useCallback(() => {
    const r = ref.current
    if (r.pushed) r.navigate(-1)
    else r.navigate(r.fallback, { replace: true, state: FIRST_OF_VISIT })
  }, [])
}

/**
 * Leaves the pages of a record that is being deleted (its settings among
 * them) for what was open before them, so that Back never opens one again;
 * with nothing before them, or nothing known, `fallback` takes this one's
 * place. Returns what is left to do once the page has gone, or null: the
 * oldest of several, opened cold, is put in the fallback's place from there.
 */
export function leaveRecord(uri, fallback) {
  const nav = getNavigator()
  const { paths, whole } = getTrail()
  const p = splitAtUri(uri)
  const before = paths.findIndex((path) => {
    const r = parseRecordRoute(path)
    return r?.nsid !== p?.collection || r?.rkey !== p?.rkey
  })
  const cold = whole && before < 0
  const replace = () => nav?.(fallback, { replace: true, state: cold ? FIRST_OF_VISIT : undefined })
  if (before > 0) nav?.(-before)
  else if (cold && paths.length > 1) {
    nav?.(1 - paths.length)
    return replace
  } else replace()
  return null
}

/**
 * leaveRecord for a page: what it is given (the delete) runs once the page
 * has gone, so it never shows the gap.
 *
 *   const leave = useLeaveRecord(tracker.uri, TRACKERS_PATH)
 *   leave(() => deleteTracker(tracker))
 */
export function useLeaveRecord(uri, fallback) {
  const gone = useRef(null)
  useEffect(
    () => () => {
      gone.current?.()
      gone.current = null
    },
    [uri],
  )
  return useCallback(
    (then) => {
      let rest = null
      gone.current = () => {
        rest?.()
        then()
      }
      rest = leaveRecord(uri, fallback)
    },
    [uri, fallback],
  )
}

/**
 * Whether the page a press was made on is still the one up, for a write that
 * goes over the network before it moves on: `const here = pageHere()` at the
 * press, `if (here())` once it has answered. Whoever has left stays where they
 * went.
 */
export function pageHere() {
  const { key } = getLocation() || {}
  return () => getLocation()?.key === key
}

const modified = (e) => e && (e.defaultPrevented || e.button > 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)

/**
 * Props for PageHeader's `back` (or a BackLink): a real link to the parent
 * (so it can be opened in a new tab or copied), whose plain click follows the
 * back rule instead.
 *
 *   <PageHeader back={useBack('/friends', 'Friends')} title="Groups and challenges" />
 */
export function useBack(fallback, label) {
  const back = useGoBack(fallback)
  return useMemo(
    () => ({
      label,
      href: fallback,
      linkAs: Link,
      onClick: (e) => {
        if (modified(e)) return
        e?.preventDefault?.()
        back()
      },
    }),
    [fallback, label, back],
  )
}

/**
 * The way back on a public page signed out (P6.19; app/PublicLayout), as
 * props for PageHeader's or SolidHero's `back` or a BackLink (`{ label,
 * href, linkAs, onClick?, state?, plain?, link? }`), or null for none.
 * `parent` is the page's public parent, `{ href, label }` (a tracker's or a
 * check-in's owner, `{ href: profilePath(did), label: 'Profile' }`), or null
 * for the root of a shared link (a profile, a challenge).
 *   - the app pushed the page: Back pops, labelled `parent.label` (else "Back")
 *   - a cold visit with a parent: the parent replaces the page, as useBack
 *     does, still the visit's first page (isPushed)
 *   - a cold visit with no parent: on a phone "What is Ethogram?", a link
 *     to the landing drawn as a text link, not a Back (`link`: it goes on,
 *     not back; ui/BackLink), that carries this address (location state
 *     `from`, so the landing's Sign in still returns here); on desktop null
 *     (the bar's brand goes there)
 * Never /friends, /friends/groups or /trackers: none of them is public. A
 * hook, so a screen calls it every render and uses it while useSignedOut().
 */
export function usePublicBack(parent) {
  const location = useLocation()
  const { pathname, search } = location
  const phone = useIsMobile()
  const href = parent?.href || null
  const label = parent?.label || null
  const pushed = isPushed(location)
  const from = returnPathFor(pathname + search)
  const back = useGoBack(href || HOME_PATH)
  return useMemo(() => {
    const onClick = (e) => {
      if (modified(e)) return
      e?.preventDefault?.()
      back()
    }
    if (pushed) return { label: label || 'Back', plain: !label, href: href || HOME_PATH, linkAs: Link, onClick }
    if (href) return { label: label || 'Back', plain: !label, href, linkAs: Link, onClick }
    if (!phone) return null
    return { label: `What is ${APP_NAME}?`, plain: true, link: true, href: HOME_PATH, linkAs: Link, state: { from } }
  }, [pushed, href, label, phone, from, back])
}
