// Record permalinks: the at-uri ⇄ pathname map that keeps every record
// deep-linkable, plus the "is this page a flow" rule the updater reads.
//
// Salvaged from the legacy `utils/sheetRoutes.js` (its page-descriptor table,
// `pathForSheet`, belongs to the legacy UI and is not carried over). The
// public permalink shapes are kept exactly, because they have been shared in
// posts, OG cards and referral links (docs/design/spec.md §6):
//
//   /profile/:actor                         someone's profile (+ /:tab)
//   /profile/:actor/:nsid/:rkey[/suffix]    a record (a tracker's page)
//   /space/:authority/:type/:skey/:did/:nsid/:rkey[/suffix]
//                                           the same record in an atproto space
//
// `:actor` is a DID (what the app writes) or a handle (what a pasted link may
// carry); `:nsid` is the full lexicon NSID. Old suffixes under a record
// (`edit`, `edit/:section`, `history`, `log`) still parse, so links keep
// resolving. Pure: only the NSID constants from trackerService are read.

import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'
import { buildSpaceRecordUri, buildSpaceUri, isSpaceUri, parseSpaceUri } from './spaceUri.js'

// Profile sub-sections reachable as `/profile/:actor/:tab`: the profile's
// three views and its two people lists (utils/friendsProfile.js#PROFILE_TABS
// and PEOPLE_TABS, which scripts/check-friends.mjs holds this list to), plus
// the names older links used (`activity`, `people`, `checkins`), which the
// profile maps onto today's tabs.
export const PROFILE_TABS = new Set(['trackers', 'check-ins', 'badges', 'followers', 'following', 'activity', 'people', 'checkins'])

/**
 * at://did/collection/rkey → `{ did, collection, rkey, space }` (or null if
 * malformed). A space-form record URI parses too, with
 * `space: { authority, type, skey }` beside the author's did.
 */
export function splitAtUri(uri) {
  if (isSpaceUri(uri)) {
    const p = parseSpaceUri(uri)
    if (!p || !p.did || !p.collection || !p.rkey) return null
    return { did: p.did, collection: p.collection, rkey: p.rkey, space: { authority: p.authority, type: p.type, skey: p.skey } }
  }
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(uri || '')
  return m ? { did: m[1], collection: m[2], rkey: m[3], space: null } : null
}

/**
 * The at-uri of a record: public, or in a space when `space` names one. null
 * for a part holding a slash (an address's `%2F`), which names no record.
 */
export function recordUri(actor, nsid, rkey, space = null) {
  if ([actor, nsid, rkey, ...Object.values(space || {})].some((part) => String(part).includes('/'))) return null
  if (space) return buildSpaceRecordUri(buildSpaceUri(space.authority, space.type, space.skey), actor, nsid, rkey)
  return `at://${actor}/${nsid}/${rkey}`
}

/**
 * The permalink for an at-uri: `/profile/:did/:nsid/:rkey[/suffix]`, or
 * `/space/:authority/:type/:skey/:did/:nsid/:rkey[/suffix]` for a record in
 * a space. null when the uri does not parse.
 */
export function recordPathForUri(uri, suffix) {
  const p = splitAtUri(uri)
  if (!p) return null
  const tail = `${p.collection}/${p.rkey}${suffix ? `/${suffix}` : ''}`
  if (p.space) return `/space/${p.space.authority}/${p.space.type}/${p.space.skey}/${p.did}/${tail}`
  return `/profile/${p.did}/${tail}`
}

// A path segment as the router reads it, or null for a malformed escape
// (`%E0%A4%A`): such an address matches no record, rather than throwing
// before the app has drawn (AppRoot reads isFlowPath on every address).
function decodeSeg(seg) {
  try {
    return decodeURIComponent(seg)
  } catch {
    return null
  }
}

/**
 * Parse a `/profile/...` or `/space/...` path into a tagged descriptor, or
 * null when it is neither (or a segment it decodes is malformed):
 *   { kind: 'profile', actor, tab }
 *   { kind: 'record', actor, nsid, rkey, space, suffix }        suffix: history | log | null
 *   { kind: 'record-edit', actor, nsid, rkey, space, section }
 */
export function parseRecordRoute(pathname) {
  const segs = (pathname || '').replace(/^\/+|\/+$/g, '').split('/').filter(Boolean)
  if (segs[0] === 'space') {
    const decoded = segs.map(decodeSeg)
    if (decoded.includes(null)) return null
    const [, authority, type, skey, actor, nsid, rkey, suffix, section] = decoded
    if (!authority || !type || !skey || !actor || !nsid || !rkey) return null
    const space = { authority, type, skey }
    if (suffix === 'edit') return { kind: 'record-edit', actor, nsid, rkey, space, section: section || null }
    return { kind: 'record', actor, nsid, rkey, space, suffix: suffix || null }
  }
  if (segs[0] !== 'profile' || segs.length < 2) return null
  const actor = decodeSeg(segs[1])
  if (actor == null) return null
  // /profile/edit is your own profile's editor (the router matches it in any case).
  if (actor.toLowerCase() === 'edit') return null
  if (segs.length === 2) return { kind: 'profile', actor, tab: null }
  if (segs.length === 3 && PROFILE_TABS.has(segs[2])) return { kind: 'profile', actor, tab: segs[2] }
  const nsid = segs[2]
  const rkey = segs[3]
  if (!rkey) return { kind: 'profile', actor, tab: null }
  const suffix = segs[4] || null
  if (suffix === 'edit') return { kind: 'record-edit', actor, nsid, rkey, space: null, section: segs[5] || null }
  return { kind: 'record', actor, nsid, rkey, space: null, suffix }
}

/**
 * Does this page hold input a reload would lose? The version service defers
 * an update while it does (hooks/useAppUpdater.js, data-map §5.5).
 *
 * The new flows (spec §6): a check-in (`/check-in/:id`) and its summary
 * (`/check-in/:id/done`, every answer still changeable), New tracker
 * (`/trackers/new` and any step under it), a check-in's setup form
 * (`/check-ins/:id`), your profile's editor (`/profile/edit`) and a tracker's
 * settings (`…/:rkey/edit[/:section]`), and writing or editing an update about
 * the app (`/updates/new`, `/updates/:rkey/edit`). First run is not a route (the shell
 * shows it while `onboardedAt` is unset), so the shell says so with
 * `{ firstRun: true }`. Overlays holding a draft (the log sheet, the composer)
 * set the busy flag themselves.
 *
 * Challenge create (P5.4) and group create (P6.10) hold a draft too, but
 * their routes are not named yet (the legacy `/challenges/new` and
 * `/settings/groups/new` redirect or go). Until a route is added here, the
 * screen passes `{ busy: true }` through its caller or calls
 * `versionService.setBusy` itself while its draft is dirty.
 */
export function isFlowPath(pathname, { firstRun = false, busy = false } = {}) {
  if (firstRun || busy) return true
  const p = `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}`
  if (p === '/trackers/new' || p.startsWith('/trackers/new/')) return true
  if (/^\/check-in\/[^/]+(\/done)?$/.test(p)) return true
  if (/^\/check-ins\/[^/]+$/.test(p)) return true
  const segs = p.split('/')
  if (segs.length === 3 && segs[1] === 'profile' && decodeSeg(segs[2])?.toLowerCase() === 'edit') return true
  if (p === '/friends/groups/new' || p === '/friends/groups/new-group') return true
  // Writing an update about the app, or editing one (D-68).
  if (/^\/updates\/(new|[^/]+\/edit)$/i.test(p)) return true
  const rr = parseRecordRoute(p)
  return !!rr && rr.kind === 'record-edit'
}

/**
 * Which composer writes to a record's collection: 'formComposer' (dataset),
 * 'timeEntry' (time), 'scorecard' (game), 'logComposer' (list), else null.
 * The old `/log` suffix resolves to the page with that composer open.
 */
export function composerForCollection(nsid) {
  if (nsid === C.dataset) return 'formComposer'
  if (nsid === C.time) return 'timeEntry'
  if (nsid === C.game) return 'scorecard'
  if (nsid === C.list) return 'logComposer'
  return null
}
