// The single owner of app URLs — the at-uri ⇄ pathname map that makes records
// deep-linkable and sheets addressable. Mirrors the TRACKER_COLLECTIONS
// centralization ethos: renaming a route touches only this file.
//
// Two kinds of URL:
//
//  1. RECORD PERMALINKS — at-uri shaped: `/profile/:actor/:nsid/:rkey` (+ `/edit`,
//     `/history`, `/log`). `:actor` is a DID (what we generate) or a handle (what
//     an external link may carry); `:nsid` is the full lexicon NSID. A bare
//     `/profile/:actor` (+ optional `/:tab`) is a user-profile permalink. These
//     COEXIST with the mobile sheets by entry point (see classifyLocation): an
//     in-app tap opens the bottom-sheet; a cold load / desktop renders a page.
//
//  2. SHEET ROUTES — transient overlays that are always sheets but still
//     addressable so the Back button closes them (create, quick-log, notifications,
//     an activity thread, …).
//
// Payload-heavy action sheets (moderation, report, bskyCompose, the dashboard/
// widget editors, challenge create) intentionally have no URL — they carry
// non-serializable targets and are opened + closed within a single flow. Their
// open functions fall back to setting uiStore directly.

import { TRACKER_COLLECTIONS as C } from '../services/trackerService.js'

// Profile sub-sections reachable as `/profile/:actor/:tab`.
const PROFILE_TABS = new Set(['activity', 'trackers', 'people'])

// Which mobile sheet a record NSID opens to. NSIDs absent here (entry, follow,
// like, preferences, non-app records, …) have no sheet — they render only as the
// generic read-only record page.
const RECORD_SHEET_TYPE = {
  [C.number]: 'detail',
  [C.time]: 'detail',
  [C.list]: 'detail',
  [C.dataset]: 'detail',
  [C.game]: 'detail',
  [C.project]: 'detail',
  [C.challenge]: 'challengeDetail',
  [C.folder]: 'folder',
}

export function sheetTypeForCollection(nsid) {
  return RECORD_SHEET_TYPE[nsid] || null
}

// at://did/collection/rkey → { did, collection, rkey } (or null if malformed).
export function splitAtUri(uri) {
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(uri || '')
  return m ? { did: m[1], collection: m[2], rkey: m[3] } : null
}

export function recordUri(actor, nsid, rkey) {
  return `at://${actor}/${nsid}/${rkey}`
}

// A record permalink for an at-uri: `/profile/:did/:nsid/:rkey[/suffix]`.
// `suffix` ∈ 'edit' | 'history' | 'log'.
export function recordPathForUri(uri, suffix) {
  const p = splitAtUri(uri)
  if (!p) return null
  return `/profile/${p.did}/${p.collection}/${p.rkey}${suffix ? `/${suffix}` : ''}`
}

// uiStore sheet descriptor → pathname (or null for the no-URL action sheets).
export function sheetToPath(sheet) {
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
    case 'logComposer':
    case 'formComposer':
    // timeEntry/scorecard's optional rkey rides history.state (the hint), not the
    // URL — the /log suffix encodes no extra params. A cold link opens fresh.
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
    default:
      return null // no-URL action sheet
  }
}

// Parse a `/profile/...` permalink. Returns a tagged descriptor or null.
export function parseRecordRoute(pathname) {
  const segs = (pathname || '').replace(/^\/+|\/+$/g, '').split('/').filter(Boolean)
  if (segs[0] !== 'profile' || segs.length < 2) return null
  const actor = decodeURIComponent(segs[1])
  // /profile/:actor  and  /profile/:actor/:tab
  if (segs.length === 2) return { kind: 'profile', actor, tab: null }
  if (segs.length === 3 && PROFILE_TABS.has(segs[2])) return { kind: 'profile', actor, tab: segs[2] }
  // /profile/:actor/:nsid/:rkey [/edit|/history|/log]
  const nsid = segs[2]
  const rkey = segs[3]
  if (!rkey) return { kind: 'profile', actor, tab: null }
  const suffix = segs[4] || null
  if (suffix === 'edit') return { kind: 'record-edit', actor, nsid, rkey }
  return { kind: 'record', actor, nsid, rkey, suffix } // suffix: history | log | null
}

// A record route → the mobile sheet it maps to (actor must be a DID, which is
// what we generate; cold links with a handle render the page, never a sheet).
function sheetFromRecordRoute(rr) {
  const uri = recordUri(rr.actor, rr.nsid, rr.rkey)
  if (rr.kind === 'profile') return { type: 'userProfile', did: rr.actor, tab: rr.tab }
  if (rr.suffix === 'history') return { type: 'history', uri }
  if (rr.suffix === 'log') {
    if (rr.nsid === C.dataset) return { type: 'formComposer', uri }
    if (rr.nsid === C.time) return { type: 'timeEntry', uri }
    if (rr.nsid === C.game) return { type: 'scorecard', uri }
    return { type: 'logComposer', uri }
  }
  const t = sheetTypeForCollection(rr.nsid)
  return t ? { type: t, uri } : null
}

// The addressable transient sheets (always overlays, never pages).
function sheetFromSheetPath(pathname) {
  switch (pathname) {
    case '/trackers/new':
      return { type: 'create' }
    case '/quick-log':
      return { type: 'quicklog' }
    case '/quick-log/edit':
      return { type: 'quicklogEdit' }
    case '/notifications':
      return { type: 'notifications' }
    case '/settings/blocked':
      return { type: 'blockedAccounts' }
    case '/folder/new':
      return { type: 'folder', uri: null }
    default:
      break
  }
  const m = /^\/activity\/([^/]+)\/([^/]+)\/?$/.exec(pathname)
  if (m) return { type: 'activity', uri: recordUri(m[1], C.entry, m[2]) }
  return null
}

// The heart of the router bridge. Given the current location (and viewport size)
// decide how the shell should render it:
//   - mode 'overlay' → render the background page + `sheet` on top (a bottom-sheet
//     on mobile / centered modal on desktop).
//   - mode 'page'    → a record/profile/edit permalink rendered as a standalone
//     page (cold load, refresh, shared link, or any desktop width).
//   - mode 'tab'     → an ordinary tab / settings / leaderboard route.
// `sheet` is the uiStore descriptor to open (null in page/tab mode). The same
// classification drives both <RouterBridge> (what to open) and <Layout> (which
// location the tab <Routes> renders against).
export function classifyLocation(location, isMobile) {
  const pathname = location?.pathname || '/'
  const hint = location?.state?.hint || {}
  const hasBackground = !!location?.state?.background

  const pure = sheetFromSheetPath(pathname)
  if (pure) return { mode: 'overlay', sheet: { ...pure, ...hint } }

  const rr = parseRecordRoute(pathname)
  if (rr) {
    if (rr.kind === 'record-edit') return { mode: 'page', sheet: null }
    // record + profile permalinks coexist: sheet in-app on mobile, page otherwise.
    // EXCEPT the two suffixes that have no page at all. AppRoutes routes only
    // `:nsid/:rkey` and `:nsid/:rkey/edit`, so classifying `/log` (the composer,
    // the form, the time entry, the scorecard) or `/history` as a page drops it
    // on the `*` redirect and the user lands on the home screen instead of the
    // thing they just asked for — on desktop at every entry point, and on a cold
    // deep link at any width. Those two are sheets everywhere; on desktop the
    // sheet takes the panel form (30-sheet.css), exactly as `/trackers/new` does.
    const noPage = rr.suffix === 'log' || rr.suffix === 'history'
    const shouldSheet = noPage || (hasBackground && isMobile)
    if (shouldSheet) {
      const base = sheetFromRecordRoute(rr)
      if (base) return { mode: 'overlay', sheet: { ...base, ...hint } }
    }
    return { mode: 'page', sheet: null }
  }

  return { mode: 'tab', sheet: null }
}
