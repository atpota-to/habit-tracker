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

// Profile sub-sections reachable as `/profile/:actor/:tab`.
const PROFILE_TABS = new Set(['activity', 'trackers', 'people'])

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

/** The at-uri of a record: public, or in a space when `space` names one. */
export function recordUri(actor, nsid, rkey, space = null) {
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

/**
 * Parse a `/profile/...` or `/space/...` path into a tagged descriptor, or
 * null when it is neither:
 *   { kind: 'profile', actor, tab }
 *   { kind: 'record', actor, nsid, rkey, space, suffix }        suffix: history | log | null
 *   { kind: 'record-edit', actor, nsid, rkey, space, section }
 */
export function parseRecordRoute(pathname) {
  const segs = (pathname || '').replace(/^\/+|\/+$/g, '').split('/').filter(Boolean)
  if (segs[0] === 'space') {
    const [, authority, type, skey, actor, nsid, rkey, suffix, section] = segs.map((x) => decodeURIComponent(x))
    if (!authority || !type || !skey || !actor || !nsid || !rkey) return null
    const space = { authority, type, skey }
    if (suffix === 'edit') return { kind: 'record-edit', actor, nsid, rkey, space, section: section || null }
    return { kind: 'record', actor, nsid, rkey, space, suffix: suffix || null }
  }
  if (segs[0] !== 'profile' || segs.length < 2) return null
  const actor = decodeURIComponent(segs[1])
  if (actor === 'edit') return null // /profile/edit is your own profile's editor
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
 * settings (`…/:rkey/edit[/:section]`). First run is not a route (the shell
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
  if (p === '/profile/edit') return true
  const rr = parseRecordRoute(p)
  return !!rr && rr.kind === 'record-edit'
}

// The legacy UI's flow pages (its wizard, Mark, composers, editors and
// choosers), kept only while that UI still routes. Deleted with it at P2.11.
const LEGACY_FLOW_PATHS = new Set([
  '/trackers/new',
  '/quick-log',
  '/quick-log/edit',
  '/folder/new',
  '/challenges/new',
  '/compose',
  '/moderate',
  '/report',
  '/insights/report',
  '/insights/chart',
  '/settings/groups/new',
  '/profile/edit',
  '/timer/reconcile',
])

/**
 * The legacy UI's flow rule, unchanged (was `sheetRoutes#isFlowPath`): one of
 * its flow pages, a record's settings or a record's `/log` composer page.
 * `hooks/useAppUpdater.js` reads it beside `isFlowPath` until the swap
 * (P2.11), which deletes it with the legacy routes.
 */
export function isLegacyFlowPath(pathname) {
  if (LEGACY_FLOW_PATHS.has(pathname)) return true
  const rr = parseRecordRoute(pathname)
  return !!rr && (rr.kind === 'record-edit' || rr.suffix === 'log')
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
