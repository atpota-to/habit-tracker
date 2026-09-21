// Opening things — the flat function API the app calls from ~95 places
// (`openDetail(uri)`, `openQuickLog()`, …), most of them not React components.
//
// Every one of them NAVIGATES: a thing you open is a page with an address
// (docs/multitrack.md §C.3, `utils/sheetRoutes.js`), so the system Back
// button, the edge swipe and a shared link all work, and the shell has no
// registry of overlays to keep in step with the URL. The descriptor rides in
// history.state as a `hint` so an in-app open paints without a round-trip
// (the composer's rkey, a feed row, a moderation target); a page opened cold
// reads what it can from the URL and closes itself if the hint was the whole
// point.
//
// The router itself is reached through state/router.js, where <RouterBridge>
// registers the live navigate() and location.

import { getNavigator, getLocation } from './router.js'
import { pathForSheet } from '../utils/sheetRoutes.js'
import { setNextNav } from '../utils/navDirection.js'
import { substrateOf } from '../constants/kinds.js'

function go(sheet, { replace = false } = {}) {
  const nav = getNavigator()
  const path = pathForSheet(sheet)
  if (!nav || !path) return
  setNextNav('push')
  nav(path, { state: { hint: sheet }, replace, viewTransition: true })
}

export function openCreate() {
  go({ type: 'create' })
}
export function openQuickLog() {
  go({ type: 'quicklog' })
}
export function openQuickLogEdit() {
  go({ type: 'quicklogEdit' })
}
// uri null = create a new folder; otherwise edit an existing one.
export function openFolder(uri = null) {
  go({ type: 'folder', uri })
}
// uri null = create a new league; otherwise clone/edit from a source
// tracker or league. `opts.invite` ({ did, handle }) seeds the wizard's
// allowlist, so "Invite to a league" from a profile carries the person it was
// pressed on.
export function openChallengeCreate(uri = null, opts = null) {
  go({ type: 'challengeCreate', uri, invite: opts?.invite || null })
}
export function openChallengeDetail(uri) {
  go({ type: 'challengeDetail', uri })
}
export function openNotifications() {
  go({ type: 'notifications' })
}
// The Bluesky composer/preview. `payload` carries the editable message,
// optional @mention chips, a link-card embed, and a `kind` ('log' |
// 'challenge' | 'invite') for the header/copy.
export function openBskyCompose(payload = {}) {
  go({ type: 'bskyCompose', payload })
}
// uri null = create a new dashboard; otherwise edit an existing one's metadata.
export function openDashboardEdit(uri = null) {
  go({ type: 'dashboardEdit', uri })
}
// Add a widget to `dashboardUri` (uri null) or edit an existing widget.
export function openWidgetEdit(dashboardUri, uri = null) {
  go({ type: 'widgetEdit', dashboardUri, uri })
}
// `replace` swaps the page you are on for the solo (a duplicate opens in
// place of the settings it was made from, so Back returns to the original).
export function openDetail(uri, { replace = false } = {}) {
  go({ type: 'detail', uri }, { replace })
}
// Full log history for one tracker — a scrollable list of every datapoint
// with inline edit/delete. Opened from the solo.
export function openHistory(uri) {
  go({ type: 'history', uri })
}
// A feed activity thread (like/reply). `item` carries the already-loaded feed
// row so the page can render the header without a round-trip; `uri` is the
// entry at-uri that likes/comments hang off.
export function openActivity(uri, item = null) {
  go({ type: 'activity', uri, item })
}
// Another user's public profile (or your own, as others see it). `actor` is an
// optional already-loaded { handle, displayName, avatar } hint so the header
// paints without a round-trip; `tab` preselects a section ('activity' |
// 'trackers' | 'people').
export function openUserProfile(did, actor = null, tab = null) {
  go({ type: 'userProfile', did, actor, tab })
}
// The list composer: a page with room to write + attach images. `uri` is the
// list tracker being written to. `rkey` edits that entry instead of writing a
// new one.
export function openLogComposer(uri, rkey = null) {
  go({ type: 'logComposer', uri, rkey })
}
// The dataset form composer. `rkey` edits that row in place. `from` is a
// DIFFERENT thing: it opens the composer in ADD mode with an earlier row's
// values already filled in, which is what the dataset solo's "Repeat <day>"
// word does (Solo-Dataset.dc.html). The write path is unchanged — it is still
// a new row.
export function openFormComposer(uri, rkey = null, { from = null } = {}) {
  go({ type: 'formComposer', uri, rkey, from })
}
// The time session page: manual add (no rkey) or edit one session in place.
export function openTimeEntry(uri, rkey = null) {
  go({ type: 'timeEntry', uri, rkey })
}
// The game scorecard: start/continue a live match (no rkey = start a new one)
// or resume the in-progress session identified by `rkey`.
export function openScorecard(uri, rkey = null) {
  go({ type: 'scorecard', uri, rkey })
}
// A single log entry (or project milestone) from your own activity timeline —
// a page to review and delete it. `item` is the already-built feed row (see
// utils/feed.js); it rides the hint.
export function openLog(item) {
  go({ type: 'log', item })
}
// Moderation (Report / Block) for a target:
//   { type:'account', did, handle }
//   { type:'tracker'|'entry'|'challenge', uri, did, collection, handle, label }
export function openModeration(target) {
  go({ type: 'moderation', target })
}
// The report reason picker for a target (same shape as openModeration).
export function openReport(target) {
  go({ type: 'report', target })
}
// Manage the accounts you've blocked.
export function openBlockedAccounts() {
  go({ type: 'blockedAccounts' })
}
// atproto Spaces: the member list of one group space, and the create-a-group
// flow. A space URI is long and the membership of a permissioned space is not
// something to put in an address bar, so the space rides the hint.
export function openSpaceMembers(space) {
  go({ type: 'spaceMembers', space })
}
export function openCreateGroup() {
  go({ type: 'createGroup' })
}
// Edit the user's own app profile.
export function openEditProfile() {
  go({ type: 'editProfile' })
}
// Level, badges & XP breakdown — the progression home, opened from the Profile
// level card (not buried in Settings).
export function openAchievements() {
  go({ type: 'achievements' })
}
// Resolve a multi-device double-stop: the stop times recorded for one session
// so the user picks the official one. Reads the conflicts from trackerStore.
export function openReconcileTimer() {
  go({ type: 'reconcileTimer' })
}
// Where a PAST entry for a track is written — the same openers the rest of
// the app uses, so Back unwinds the way it always does: a number track's
// history page (it writes a past day), otherwise the track's own composer.
// `replace` swaps the current page for it (the chooser page does that, so
// Back from the composer returns to the Log, not to the question).
export function openPastEntry(tracker, { replace = false } = {}) {
  if (!tracker) return
  const substrate = substrateOf(tracker)
  const uri = tracker.uri
  if (substrate === 'number') return go({ type: 'history', uri }, { replace })
  if (substrate === 'time') return go({ type: 'timeEntry', uri }, { replace })
  if (substrate === 'list') return go({ type: 'logComposer', uri }, { replace })
  if (substrate === 'dataset') return go({ type: 'formComposer', uri }, { replace })
  if (substrate === 'game') return go({ type: 'scorecard', uri }, { replace })
  return go({ type: 'detail', uri }, { replace })
}
// Which clock should run? (the transport's Record with more than one time
// track and none used yet) — a page of rows (ChooserPage).
export function openRecordChooser() {
  go({ type: 'record' })
}
// Which track takes a past entry? (the Log's "Add a past entry").
export function openPastEntryChooser() {
  go({ type: 'pastEntry' })
}

// Leave the page you are on: Back when the app pushed it, else `fallback`
// (a page opened cold, from a shared link, still has a way in rather than
// out). Pages use hooks/useClosePage.js; this is the same move for callers
// that are not components.
export function closeSheet(fallback = '/') {
  const nav = getNavigator()
  const cur = getLocation()
  if (!nav) return
  setNextNav('pop')
  if (cur && cur.key !== 'default') nav(-1)
  else nav(fallback, { replace: true, viewTransition: true })
}
export const goBack = closeSheet
