// Navigation helpers for the new routes (architecture.md "Routing and
// navigation"; the replacements for the legacy `state/uiStore.js` open*
// helpers, data-map §8).
//
// Two halves:
//   - paths (pure): what a link's href is. `trackerPath(uri)`,
//     `checkinPath(id)`, `profilePath(did)`, `activityPath(did, rkey)`,
//     `challengePath(uri)` and friends; `recordKind(nsid)` and
//     `tabForPath(pathname, { did, handle })` for the route table and the shell.
//   - movers: open* functions any code can call (a store callback, a toast
//     action), through the navigate() RouterBridge registers in
//     state/router.js; `goBack(fallback)` and the `useBack(fallback)` hook
//     for the way out of a sub-page.
//
// The back rule (was hooks/useClosePage): go back in history when the app
// pushed this page (React Router gives the first entry of a visit the key
// 'default'), else REPLACE with the parent, so a page opened cold from a
// shared link still leads into the app rather than out of it.

import { useCallback, useMemo, useRef } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { getLocation, getNavigator } from '../state/router.js'
import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'
import { SUBSTRATE_ORDER } from '../constants/kinds.js'
import { parseRecordRoute, recordPathForUri, splitAtUri } from '../utils/permalinks.js'

/* ==========================================================================
   Paths
   ========================================================================== */

const TRACKER_NSIDS = new Set(SUBSTRATE_ORDER.map((s) => C[s]).filter(Boolean))

/**
 * What a record collection opens as: 'tracker' (the six tracker lexicons),
 * 'challenge', 'entry' (one logged entry: the activity screen), 'folder'
 * (no screen of its own, D-13), or null.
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
export const TRACKERS_PATH = '/trackers'
export const BOARD_PATH = '/trackers/board'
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
  if (typeof didOrUri === 'string' && didOrUri.startsWith('at://')) {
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
 *   { redirect: '/trackers?group=folder' }      a folder (no screen of its own, D-13)
 *   { screen: 'NotFound' }                      anything else, or an unknown suffix
 */
export function recordTarget(pathname) {
  const rr = parseRecordRoute(pathname)
  if (!rr || rr.kind === 'profile') return { screen: 'NotFound' }
  const kind = recordKind(rr.nsid)
  const plain = rr.kind === 'record' && !rr.suffix
  if (kind === 'folder') return { redirect: `${TRACKERS_PATH}?group=folder` }
  if (kind === 'challenge' && plain) return { screen: 'Challenge' }
  if (kind === 'entry' && plain) return { screen: 'Activity' }
  if (kind === 'tracker') {
    if (rr.kind === 'record-edit') return { screen: 'TrackerSettings', props: { section: rr.section } }
    if (!rr.suffix || rr.suffix === 'history' || rr.suffix === 'log') return { screen: 'Tracker', props: { suffix: rr.suffix } }
  }
  return { screen: 'NotFound' }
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
    if (!rr) return 'you'
    if (rr.kind === 'profile') return isMe(rr.actor, me) ? 'you' : 'friends'
    const kind = recordKind(rr.nsid)
    if (kind === 'challenge' || kind === 'entry') return 'friends'
    if (kind === 'tracker' || kind === 'folder') return !myDid || isMe(rr.actor, me) ? 'trackers' : 'friends'
    return null
  }
  return null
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
export const openCreate = () => go(NEW_TRACKER_PATH)
export const openFriends = () => go(FRIENDS_PATH)
export const openGroups = () => go(GROUPS_PATH)
export const NEW_CHALLENGE_PATH = '/friends/groups/new'
export const openNewChallenge = () => go(NEW_CHALLENGE_PATH)
export const NEW_GROUP_PATH = '/friends/groups/new-group'
export const openNewGroup = () => go(NEW_GROUP_PATH)
export const openYou = () => go(YOU_PATH)
export const openCheckins = () => go(CHECKINS_PATH)
export const openSettings = () => go(SETTINGS_PATH)
export const SPACES_PATH = '/settings/spaces'
export const openSpaces = () => go(SPACES_PATH)
export const INVITES_PATH = '/settings/invites'
export const openInvites = () => go(INVITES_PATH)
export const openNotifications = () => go('/notifications')
export const openAchievements = () => go('/achievements')
export const openLeaderboard = () => go('/leaderboard')
export const openEditProfile = () => go('/profile/edit')
export const openBlockedAccounts = () => go('/settings/blocked')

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
  const path = typeof didOrUri === 'string' && didOrUri.startsWith('at://') ? activityPath(didOrUri) : activityPath(didOrUri, rkey)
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

/** Did the app push the current page (so Back can pop it)? */
export function canGoBack(location = getLocation()) {
  return !!location && location.key !== 'default'
}

/** Leave the page: back when the app pushed it, else replace with `fallback`. */
export function goBack(fallback = HOME_PATH) {
  const nav = getNavigator()
  if (!nav) return false
  if (canGoBack()) nav(-1)
  else nav(fallback, { replace: true })
  return true
}
export const closeSheet = goBack

/** goBack as a stable callback for a component (the old useClosePage). */
export function useGoBack(fallback = HOME_PATH) {
  const navigate = useNavigate()
  const location = useLocation()
  const ref = useRef(null)
  ref.current = { navigate, key: location.key, fallback }
  return useCallback(() => {
    const r = ref.current
    if (r.key !== 'default') r.navigate(-1)
    else r.navigate(r.fallback, { replace: true })
  }, [])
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
