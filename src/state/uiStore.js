// Tiny global store for transient UI (which sheet is open). Sheets are rendered
// once at the shell level and opened from anywhere.
//
// The URL is the source of truth for what's open: the open functions below
// NAVIGATE (via the router bridge in state/router.js) to the sheet/record's
// pathname, and <RouterBridge> maps the location back into this store. So the Back
// button closes sheets, records are deep-linkable, and this store stays the single
// render source that <Sheets> and useUI read — unchanged. The no-URL action sheets
// (moderation, report, bskyCompose, the dashboard/widget editors, challenge
// create) have no pathname and fall back to setting state directly.
import { useSyncExternalStore } from 'react'
import { getNavigator, getLocation } from './router.js'
import { sheetToPath } from '../utils/sheetRoutes.js'

let state = { sheet: null } // null | { type:'create' } | { type:'detail', uri } | { type:'quicklog' }
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

// Internal setter used ONLY by <RouterBridge> to reflect the current location
// into the store. App code should call the open*/closeSheet helpers below.
export function _setSheet(sheet) {
  // Avoid needless re-renders when the location resolves to the same sheet.
  if (sameSheet(state.sheet, sheet)) return
  state = { sheet }
  emit()
}
function sameSheet(a, b) {
  if (a === b) return true
  if (!a || !b) return false
  return a.type === b.type && a.uri === b.uri && a.did === b.did && a.tab === b.tab && a.rkey === b.rkey
}

// Set state directly (for no-URL action sheets), bypassing navigation.
function setDirect(sheet) {
  state = { sheet }
  emit()
}

// Open a sheet by navigating to its pathname (so it's addressable + Back closes
// it). `sheet` is the full descriptor; its non-id fields ride in history.state as
// a `hint` so an in-app open paints without a round-trip (a cold deep-link lacks
// the hint and the sheet reloads from its id). Falls back to setting state
// directly for no-URL action sheets or before the router has registered.
function open(sheet) {
  const nav = getNavigator()
  const path = sheetToPath(sheet)
  if (nav && path) {
    const cur = getLocation()
    // Preserve the ORIGINAL underlying page so opening a sheet from a sheet still
    // unwinds Back → sheet → sheet → page. Store a lightweight, serializable copy.
    const background = cur?.state?.background || { pathname: cur?.pathname || '/', search: cur?.search || '' }
    nav(path, { state: { background, hint: sheet } })
    return
  }
  setDirect(sheet)
}

export function openCreate() {
  open({ type: 'create' })
}
export function openQuickLog() {
  open({ type: 'quicklog' })
}
export function openQuickLogEdit() {
  open({ type: 'quicklogEdit' })
}
// uri null = create a new folder; otherwise edit an existing one.
export function openFolder(uri = null) {
  open({ type: 'folder', uri })
}
// uri null = create a new challenge; otherwise edit an existing one. The editor
// carries a source tracker/challenge uri, so it stays a no-URL action sheet.
// `opts.invite` ({ did, handle }) seeds the wizard's allowlist, so "Invite to a
// league" from a profile carries the person it was pressed on.
export function openChallengeCreate(uri = null, opts = null) {
  setDirect({ type: 'challengeCreate', uri, invite: opts?.invite || null })
}
export function openChallengeDetail(uri) {
  open({ type: 'challengeDetail', uri })
}
export function openNotifications() {
  open({ type: 'notifications' })
}
// The Bluesky composer/preview. `payload` carries the editable message, optional
// @mention chips, a link-card embed, and a `kind` ('log' | 'challenge' | 'invite')
// for the header/copy. Used both to preview a first auto-post and to share
// challenge invites / referral links to Bluesky. No-URL action sheet.
export function openBskyCompose(payload = {}) {
  setDirect({ type: 'bskyCompose', payload })
}
// uri null = create a new dashboard; otherwise edit an existing one's metadata.
// No-URL action sheet (invoked from InsightsView).
export function openDashboardEdit(uri = null) {
  setDirect({ type: 'dashboardEdit', uri })
}
// Add a widget to `dashboardUri` (uri null) or edit an existing widget. No-URL
// action sheet.
export function openWidgetEdit(dashboardUri, uri = null) {
  setDirect({ type: 'widgetEdit', dashboardUri, uri })
}
export function openDetail(uri) {
  open({ type: 'detail', uri })
}
// Full log history for one tracker — a scrollable list of every datapoint with
// inline edit/delete. Opened from the tracker detail sheet.
export function openHistory(uri) {
  open({ type: 'history', uri })
}
// A feed activity thread (like/reply). `item` carries the already-loaded feed
// row so the sheet can render the header without a round-trip; `uri` is the
// entry at-uri that likes/comments hang off.
export function openActivity(uri, item = null) {
  open({ type: 'activity', uri, item })
}
// Another user's public profile (or your own, as others see it). `actor` is an
// optional already-loaded { handle, displayName, avatar } hint so the header
// paints without a round-trip; `tab` preselects a section ('activity' |
// 'trackers' | 'people').
export function openUserProfile(did, actor = null, tab = null) {
  open({ type: 'userProfile', did, actor, tab })
}
// The logbook composer: a dedicated sheet with room to write + attach images.
// `uri` is the logbook tracker being written to.
// `rkey` (like openTimeEntry) edits that page instead of writing a new one.
export function openLogComposer(uri, rkey = null) {
  open({ type: 'logComposer', uri, rkey })
}
// The Structured (dataset) form composer: a dedicated sheet with a multi-field
// entry form + note + images. `uri` is the dataset tracker being written to.
// `rkey` (like openTimeEntry) edits that row instead of writing a new one.
// `rkey` edits that row in place. `from` is a DIFFERENT thing: it opens the
// composer in ADD mode with an earlier row's values already filled in, which
// is what the dataset solo's "Repeat <day>" word does (Solo-Dataset.dc.html).
// The write path is unchanged — it is still a new row.
export function openFormComposer(uri, rkey = null, { from = null } = {}) {
  open({ type: 'formComposer', uri, rkey, from })
}
// The Time session sheet: manual add (no rkey) or edit one session in place.
// `uri` is the time tracker; `rkey` rides the descriptor (the history.state
// hint — the /log route encodes no extra params), so a cold deep-link opens
// in add mode.
export function openTimeEntry(uri, rkey = null) {
  open({ type: 'timeEntry', uri, rkey })
}
// The Game scorecard sheet: start/continue a live match (no rkey = start a new
// one) or resume the in-progress session identified by `rkey`. `uri` is the game
// tracker; `rkey` rides the descriptor hint (the /log route encodes no params).
export function openScorecard(uri, rkey = null) {
  open({ type: 'scorecard', uri, rkey })
}
// A single log entry (or project milestone) from your own activity timeline —
// opens a detail sheet where you can review and delete it. `item` is the
// already-built feed row (see utils/feed.js). No-URL action sheet.
export function openLog(item) {
  setDirect({ type: 'log', item })
}
// Moderation action sheet (Report / Block) for a target:
//   { type:'account', did, handle }
//   { type:'tracker'|'entry'|'challenge', uri, did, collection, handle, label }
// No-URL action sheet (carries a non-serializable target).
export function openModeration(target) {
  setDirect({ type: 'moderation', target })
}
// The report reason picker for a target (same shape as openModeration). No-URL.
export function openReport(target) {
  setDirect({ type: 'report', target })
}
// Manage the accounts you've blocked.
export function openBlockedAccounts() {
  open({ type: 'blockedAccounts' })
}
// atproto Spaces: the member list of one group space, and the create-a-group
// flow. No-URL action sheets — a space URI is long and the membership of a
// permissioned space isn't something to put in a shareable address bar.
export function openSpaceMembers(space) {
  setDirect({ type: 'spaceMembers', space })
}
export function openCreateGroup() {
  setDirect({ type: 'createGroup' })
}
// Edit the user's own app profile. Routed through the shared sheet flow (like
// every other sheet) so it renders OUTSIDE the page's transform — a sheet
// rendered locally inside a transformed/padded page can't fill the viewport.
export function openEditProfile() {
  open({ type: 'editProfile' })
}
// Level, badges & XP breakdown — the progression home, opened from the Profile
// level card (not buried in Settings).
export function openAchievements() {
  state = { sheet: { type: 'achievements' } }
  emit()
}
// Resolve a multi-device double-stop: a small sheet listing the two (or more)
// stop times recorded for one session so the user picks the official one. Reads
// the conflicts from trackerStore; no payload needed. No-URL action sheet.
export function openReconcileTimer() {
  setDirect({ type: 'reconcileTimer' })
}
export function closeSheet() {
  const nav = getNavigator()
  const cur = getLocation()
  // URL-backed sheet: unwind history to the underlying page (Back semantics).
  if (nav && cur?.state?.background) {
    nav(cur.state.background)
    return
  }
  // URL-backed sheet reached cold (no history to pop): go home.
  if (nav && sheetToPath(state.sheet)) {
    nav('/')
    return
  }
  // No-URL action sheet: just clear it.
  setDirect(null)
}

export function useUI() {
  return useSyncExternalStore(subscribe, () => state)
}
