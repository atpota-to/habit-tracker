// The single owner of app URLs — the at-uri ⇄ pathname map that makes every
// record deep-linkable and every screen a page with an address. Mirrors the
// TRACKER_COLLECTIONS centralization ethos: renaming a route touches only this
// file.
//
// Two kinds of URL:
//
//  1. RECORD PERMALINKS — at-uri shaped: `/profile/:actor/:nsid/:rkey` plus the
//     pages hung off a record: `/edit` (settings), `/edit/:section` (the goal,
//     fields or categories editor), `/history` (a track's own Log) and `/log`
//     (the composer that writes to it). `:actor` is a DID (what we generate) or
//     a handle (what an external link may carry); `:nsid` is the full lexicon
//     NSID. A bare `/profile/:actor` (+ optional `/:tab`) is a user profile.
//     A record in an atproto SPACE (utils/spaceUri.js: `at://{authority}/space/
//     {type}/{skey}/{did}/{coll}/{rkey}`) is addressed the same way under
//     `/space/:authority/:type/:skey/:did/:nsid/:rkey` with the same suffixes,
//     so a private track, its settings and its composer are pages like any
//     other — the address names a permissioned repo nobody else can read.
//
//  2. SCREEN ROUTES — the pages that are not a record: the wizard, Mark, the
//     notifications, a report, the Bluesky composer, … Every screen has one,
//     so the system Back button and the edge swipe unwind everything. A page
//     whose inputs are not serializable (a moderation target, a compose
//     payload) carries them in history.state as a `hint`; opened cold, without
//     one, such a page simply closes itself.
//
// There are no sheets (docs/multitrack.md §C.3): a thing you open is a page.

import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'
import { buildSpaceRecordUri, buildSpaceUri, isSpaceUri, parseSpaceUri } from './spaceUri.js'

// Profile sub-sections reachable as `/profile/:actor/:tab`.
const PROFILE_TABS = new Set(['activity', 'trackers', 'people'])

// at://did/collection/rkey → { did, collection, rkey } (or null if malformed).
// A space-form record URI parses too, with `space: { authority, type, skey }`
// beside the author's did — never by hand (utils/spaceUri.js owns the form).
export function splitAtUri(uri) {
  if (isSpaceUri(uri)) {
    const p = parseSpaceUri(uri)
    if (!p || !p.did || !p.collection || !p.rkey) return null
    return { did: p.did, collection: p.collection, rkey: p.rkey, space: { authority: p.authority, type: p.type, skey: p.skey } }
  }
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(uri || '')
  return m ? { did: m[1], collection: m[2], rkey: m[3], space: null } : null
}

// The at-uri of a record: public, or in a space when `space` names one.
export function recordUri(actor, nsid, rkey, space = null) {
  if (space) return buildSpaceRecordUri(buildSpaceUri(space.authority, space.type, space.skey), actor, nsid, rkey)
  return `at://${actor}/${nsid}/${rkey}`
}

// A record permalink for an at-uri: `/profile/:did/:nsid/:rkey[/suffix]`, or
// `/space/:authority/:type/:skey/:did/:nsid/:rkey[/suffix]` for a record in a
// space. `suffix` ∈ 'edit' | 'edit/goal' | 'edit/fields' | 'edit/categories' |
// 'history' | 'log'.
export function recordPathForUri(uri, suffix) {
  const p = splitAtUri(uri)
  if (!p) return null
  const tail = `${p.collection}/${p.rkey}${suffix ? `/${suffix}` : ''}`
  if (p.space) return `/space/${p.space.authority}/${p.space.type}/${p.space.skey}/${p.did}/${tail}`
  return `/profile/${p.did}/${tail}`
}

// The screen a page descriptor lives at. Every type has a path.
export function pathForSheet(sheet) {
  if (!sheet) return null
  switch (sheet.type) {
    case 'detail':
    case 'challengeDetail':
      return recordPathForUri(sheet.uri)
    case 'folder':
      return sheet.uri ? recordPathForUri(sheet.uri) : '/folder/new'
    case 'userProfile':
      return sheet.did ? `/profile/${sheet.did}${sheet.tab ? `/${sheet.tab}` : ''}` : null
    case 'history':
      return recordPathForUri(sheet.uri, 'history')
    // The composers: which one opens is decided by the record's NSID
    // (RecordLog.jsx). An rkey (edit that entry) or `from` (repeat a row)
    // rides the hint — the /log suffix encodes no extra params, so a cold
    // link opens fresh.
    case 'logComposer':
    case 'formComposer':
    case 'timeEntry':
    case 'scorecard':
      return recordPathForUri(sheet.uri, 'log')
    case 'activity': {
      const p = splitAtUri(sheet.uri)
      return p ? `/activity/${p.did}/${p.rkey}` : null
    }
    case 'create':
      return '/trackers/new'
    case 'quicklog':
      return '/quick-log'
    case 'quicklogEdit':
      return '/quick-log/edit'
    case 'notifications':
      return '/notifications'
    case 'blockedAccounts':
      return '/settings/blocked'
    case 'createGroup':
      return '/settings/groups/new'
    case 'spaceMembers':
      return '/settings/spaces/members'
    case 'achievements':
      return '/achievements'
    case 'editProfile':
      return '/profile/edit'
    case 'challengeCreate':
      return '/challenges/new'
    case 'bskyCompose':
      return '/compose'
    case 'moderation':
      return '/moderate'
    case 'report':
      return '/report'
    case 'dashboardEdit':
      return '/insights/report'
    case 'widgetEdit':
      return '/insights/chart'
    case 'log':
      return '/log/entry'
    case 'reconcileTimer':
      return '/timer/reconcile'
    case 'record':
      return '/record'
    case 'pastEntry':
      return '/log/past'
    default:
      return null
  }
}

// Parse a `/profile/...` or `/space/...` permalink. Returns a tagged
// descriptor or null.
export function parseRecordRoute(pathname) {
  const segs = (pathname || '').replace(/^\/+|\/+$/g, '').split('/').filter(Boolean)
  if (segs[0] === 'space') {
    // /space/:authority/:type/:skey/:did/:nsid/:rkey [/edit[/section] | /history | /log]
    const [, authority, type, skey, actor, nsid, rkey, suffix, section] = segs.map((x) => decodeURIComponent(x))
    if (!authority || !type || !skey || !actor || !nsid || !rkey) return null
    const space = { authority, type, skey }
    if (suffix === 'edit') return { kind: 'record-edit', actor, nsid, rkey, space, section: section || null }
    return { kind: 'record', actor, nsid, rkey, space, suffix: suffix || null }
  }
  if (segs[0] !== 'profile' || segs.length < 2) return null
  const actor = decodeURIComponent(segs[1])
  if (actor === 'edit') return null // /profile/edit is your own profile's editor
  // /profile/:actor  and  /profile/:actor/:tab
  if (segs.length === 2) return { kind: 'profile', actor, tab: null }
  if (segs.length === 3 && PROFILE_TABS.has(segs[2])) return { kind: 'profile', actor, tab: segs[2] }
  // /profile/:actor/:nsid/:rkey [/edit[/section] | /history | /log]
  const nsid = segs[2]
  const rkey = segs[3]
  if (!rkey) return { kind: 'profile', actor, tab: null }
  const suffix = segs[4] || null
  if (suffix === 'edit') return { kind: 'record-edit', actor, nsid, rkey, space: null, section: segs[5] || null }
  return { kind: 'record', actor, nsid, rkey, space: null, suffix } // suffix: history | log | null
}

// The pages that may hold unsaved input, so an auto-refresh waits for them
// to close (hooks/useAppUpdater.js).
const FLOW_PATHS = new Set([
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
export function isFlowPath(pathname) {
  if (FLOW_PATHS.has(pathname)) return true
  const rr = parseRecordRoute(pathname)
  return !!rr && (rr.kind === 'record-edit' || rr.suffix === 'log')
}

// The composer a record's `/log` page opens, by collection.
export function composerForCollection(nsid) {
  if (nsid === C.dataset) return 'formComposer'
  if (nsid === C.time) return 'timeEntry'
  if (nsid === C.game) return 'scorecard'
  if (nsid === C.list) return 'logComposer'
  return null
}
