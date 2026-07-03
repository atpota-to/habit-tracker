// Tiny global store for transient UI (which sheet is open). Sheets are rendered
// once at the shell level and opened from anywhere.
import { useSyncExternalStore } from 'react'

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

export function openCreate() {
  state = { sheet: { type: 'create' } }
  emit()
}
export function openQuickLog() {
  state = { sheet: { type: 'quicklog' } }
  emit()
}
export function openQuickLogEdit() {
  state = { sheet: { type: 'quicklogEdit' } }
  emit()
}
// uri null = create a new folder; otherwise edit an existing one.
export function openFolder(uri = null) {
  state = { sheet: { type: 'folder', uri } }
  emit()
}
// uri null = create a new challenge; otherwise edit an existing one.
export function openChallengeCreate(uri = null) {
  state = { sheet: { type: 'challengeCreate', uri } }
  emit()
}
export function openChallengeDetail(uri) {
  state = { sheet: { type: 'challengeDetail', uri } }
  emit()
}
export function openNotifications() {
  state = { sheet: { type: 'notifications' } }
  emit()
}
// The Bluesky composer/preview. `payload` carries the editable message, optional
// @mention chips, a link-card embed, and a `kind` ('log' | 'challenge' | 'invite')
// for the header/copy. Used both to preview a first auto-post and to share
// challenge invites / referral links to Bluesky.
export function openBskyCompose(payload = {}) {
  state = { sheet: { type: 'bskyCompose', payload } }
  emit()
}
// uri null = create a new dashboard; otherwise edit an existing one's metadata.
export function openDashboardEdit(uri = null) {
  state = { sheet: { type: 'dashboardEdit', uri } }
  emit()
}
// Add a widget to `dashboardUri` (uri null) or edit an existing widget.
export function openWidgetEdit(dashboardUri, uri = null) {
  state = { sheet: { type: 'widgetEdit', dashboardUri, uri } }
  emit()
}
export function openDetail(uri) {
  state = { sheet: { type: 'detail', uri } }
  emit()
}
// Full log history for one tracker — a scrollable list of every datapoint with
// inline edit/delete. Opened from the tracker detail sheet.
export function openHistory(uri) {
  state = { sheet: { type: 'history', uri } }
  emit()
}
// A feed activity thread (like/reply). `item` carries the already-loaded feed
// row so the sheet can render the header without a round-trip; `uri` is the
// entry at-uri that likes/comments hang off.
export function openActivity(uri, item = null) {
  state = { sheet: { type: 'activity', uri, item } }
  emit()
}
// Another user's public profile (or your own, as others see it). `actor` is an
// optional already-loaded { handle, displayName, avatar } hint so the header
// paints without a round-trip; `tab` preselects a section ('activity' |
// 'trackers' | 'people').
export function openUserProfile(did, actor = null, tab = null) {
  state = { sheet: { type: 'userProfile', did, actor, tab } }
  emit()
}
// The logbook composer: a dedicated sheet with room to write + attach images.
// `uri` is the logbook tracker being written to.
export function openLogComposer(uri) {
  state = { sheet: { type: 'logComposer', uri } }
  emit()
}
// The Structured (dataset) form composer: a dedicated sheet with a multi-field
// entry form + note + images. `uri` is the dataset tracker being written to.
export function openFormComposer(uri) {
  state = { sheet: { type: 'formComposer', uri } }
  emit()
}
// A single log entry (or project milestone) from your own activity timeline —
// opens a detail sheet where you can review and delete it. `item` is the
// already-built feed row (see utils/feed.js).
export function openLog(item) {
  state = { sheet: { type: 'log', item } }
  emit()
}
// Moderation action sheet (Report / Block) for a target:
//   { type:'account', did, handle }
//   { type:'tracker'|'entry'|'challenge', uri, did, collection, handle, label }
export function openModeration(target) {
  state = { sheet: { type: 'moderation', target } }
  emit()
}
// The report reason picker for a target (same shape as openModeration).
export function openReport(target) {
  state = { sheet: { type: 'report', target } }
  emit()
}
// Manage the accounts you've blocked.
export function openBlockedAccounts() {
  state = { sheet: { type: 'blockedAccounts' } }
  emit()
}
// Level, badges & XP breakdown — the progression home, opened from the Profile
// level card (not buried in Settings).
export function openAchievements() {
  state = { sheet: { type: 'achievements' } }
  emit()
}
export function closeSheet() {
  state = { sheet: null }
  emit()
}

export function useUI() {
  return useSyncExternalStore(subscribe, () => state)
}
