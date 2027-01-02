// App-wide overlays (architecture.md "Overlays"): the sheets and dialogs that
// can open over any route, held in one tiny store and drawn by
// app/OverlayHost.jsx, which the root mounts above the gate. Local sheets
// (a screen's own confirm) stay local state in their screen.
//
//   const id = openOverlay('compose', payload)
//   closeOverlay(id)
//   const { open, held } = useOverlays()
//
// Kinds: 'compose' (the Bluesky composer, app/Composer.jsx), 'log' (the log
// sheet), 'add' (the sheet behind the tab bar's plus, openAddSheet, D-76),
// 'report' (openReport), 'import' (a workout's Import from a file,
// openImportSheet, P8.6), 'accounts' (switching and adding accounts,
// openAccounts, P9.1) and 'library' (a book, a film or a coffee kept in Bookhive,
// Popfeed or Arabica, openLibrarySheet, D-31, D-82), 'support' (Support the app,
// openSupport: the Support card, the sidebar's link and every place a free
// limit is met, D-43, D-47) and 'moderate' (a moderator's confirm before an
// account is kept off feeds or stopped showing, openModerate, D-66) and
// 'invite' (Invite friends, openInvite, D-78) and 'referral' (who invited a
// new account, openReferral, D-78).
// 'palette' (Search and commands, openPalette, D-49) and what it can make
// without a page of its own: 'newArea' (openNewArea) and 'newBoard'
// (openNewBoard). These act as the account
// (OVERLAY_NEEDS_ACCOUNT), so signed out (a public page, D-22) OverlayHost
// closes one at once: signed out, the sign-in page lists the accounts.
// 'shortcuts' (the keys, openShortcuts) only reads this device's setting. And
// 'leave' (a trip to another site would lose a change: leaveHandler, asked
// for through state/uiStore.js#askToLeave), 'who' (who can see a health
// tracker about to be copied, askWhoCanSee, D-35) and 'supporter' (what a
// supporter badge means, openSupporter, D-47: it only says, so it opens
// signed out too) and 'bskyApps' (which Bluesky app to open something in, or
// to always use, openBskyApps, D-72: signed out it opens a profile). A
// group's members
// are a block on the group page (screens/groups/GroupPage.jsx, whose sheets
// for adding people and naming the group are its own), and the double-stop
// resolver is a card on the tracker's page
// (screens/tracker/time/ReconcileCard.jsx); neither is an overlay.
//
// The Bluesky composer is asked for through state/uiStore.js#openBskyCompose,
// by screens and by the tracker store (the first auto-share preview and
// previewTrackerShare, data-map §2.19), which can't import the app; so
// OverlayHost registers `composeHandler` there (setBskyComposeHandler). It
// must never interrupt a check-in: a payload that arrives while the check-in
// flow is on screen, or while another overlay is open, is HELD and opens once
// the flow ends (the summary counts as the end) and nothing else is open.
// `holdsCompose` decides; OverlayHost releases.
//
// An overlay holding a draft says so with `setOverlayBusy(id, true)`, and the
// root defers a pending app update while any is busy (data-map §5.5). The
// import sheet is an overlay for that reason: while it holds the workouts
// read from files, a waiting update never reloads over them. A sheet drawn
// without its id finds its own overlay by kind and payload (`findOverlay`).

import { useSyncExternalStore } from 'react'
import { healthAsks } from '../utils/healthData.js'

let seq = 0
let state = { open: [], held: [] }
const listeners = new Set()

function emit(next) {
  state = next
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

/** { open: [{ id, kind, payload, busy }], held: [{ id, kind, payload }] } */
export function getOverlays() {
  return state
}
export function useOverlays() {
  return useSyncExternalStore(subscribe, getOverlays, getOverlays)
}

/** Open an overlay now; returns its id. */
export function openOverlay(kind, payload = null) {
  const id = `ov${++seq}`
  emit({ ...state, open: [...state.open, { id, kind, payload, busy: false }] })
  return id
}

/**
 * Log something outside a check-in (spec §6, D4b): the log sheet for one
 * tracker (or the tracker picker when `trackerUri` is null), for today or
 * `date` ('YYYY-MM-DD'). Drawn by screens/log/LogSheet.jsx.
 */
export function openLogSheet(trackerUri = null, { date = null } = {}) {
  return openOverlay('log', { trackerUri, date })
}

/**
 * The tab bar's plus (D-76): a press on a tracker logs it, and under them what
 * can be started. One at a time, so a second press while it opens returns the
 * one on its way. Drawn by screens/add/AddSheet.jsx.
 */
export function openAddSheet() {
  return findOverlay('add') || openOverlay('add')
}

/**
 * Import workouts from GPX and FIT files into a workout tracker (D-28
 * decision 4, P8.6): the sheet that reads the files in memory, lists the
 * workouts found and writes the ones picked. Drawn by
 * screens/tracker/workout/ImportSheet.jsx.
 */
export function openImportSheet(trackerUri) {
  return openOverlay('import', { trackerUri })
}

/**
 * A book, a film or a coffee (D-31, P10; D-82, P56): the sheet that makes one
 * and keeps it in Bookhive, Popfeed or Arabica, or edits one already there
 * (`uri`, its record: a book, a diary entry, a brew, a bag of beans, a brewer
 * or a grinder; `film` a watchlist film to log; `add` 'bean' a new bag rather
 * than a brew). Drawn by screens/library/LibrarySheet.jsx.
 */
export function openLibrarySheet(trackerUri, { uri = null, film = null, add = null } = {}) {
  return openOverlay('library', { trackerUri, uri, film, ...(add ? { add } : {}) })
}

/**
 * Report a person, a tracker, an entry, a reply or a challenge (data-map
 * §6.15). `target` is { type: 'account'|'tracker'|'entry'|'comment'|'challenge',
 * did, uri?, collection?, handle?, name?, trackerName? }. Drawn by
 * screens/moderation/ReportSheet.jsx.
 */
export function openReport(target) {
  return openOverlay('report', { target })
}

/**
 * A moderator's confirm before an account is kept off feeds or no longer
 * shown (D-66): `target` is a report's, `choice` one of
 * utils/moderator.js#moderatorChoices. Drawn by
 * screens/moderation/ModerateSheet.jsx.
 */
export function openModerate(target, choice) {
  return openOverlay('moderate', { target, choice })
}

/**
 * The accounts this device has signed in with: switch to one, add one, sign
 * out of another or forget one (P9.1). `intent` 'add' opens on Add an
 * account. Drawn by screens/accounts/AccountsSheet.jsx.
 */
export function openAccounts(intent = null) {
  return openOverlay('accounts', { intent })
}

/** Support the app: what it lifts and how to (D-43). Drawn by screens/settings/SupportSheet.jsx. */
export function openSupport() {
  return openOverlay('support')
}

/**
 * Invite friends (D-78): to the app, or to a challenge or a group of yours.
 * `to` opens it on one of those (utils/inviteTargets.js#challengeTarget or
 * groupTarget; null for one in a space, which no link opens: the caller offers
 * none). Drawn by screens/invite/InviteSheet.jsx.
 */
export function openInvite(to = null) {
  return openOverlay('invite', { to: to?.id ? to : null })
}

/** Who invited you, asked of a new account (D-78). `referrer` is the store's pendingReferrer. Drawn by screens/settings/ReferralSheet.jsx. */
export function openReferral(referrer) {
  return findOverlay('referral') || openOverlay('referral', { referrer })
}

/**
 * What a supporter badge means, and whose it is (D-47): opened by a press on
 * the badge. `name` is the person's name as printed beside it, `own` your own
 * badge. It acts as nobody, so it opens signed out too (a public profile).
 * Drawn by screens/you/SupporterSheet.jsx.
 */
export function openSupporter({ name = '', own = false } = {}) {
  return openOverlay('supporter', { name, own })
}

/**
 * The Bluesky apps (D-72): which one to open `target` in (a profile, a post,
 * or a post still to be written: utils/bskyApps.js); with none, the setting,
 * which one to always use. `onOpened` is told when an app was opened. Ask for
 * a target through app/bluesky.js#openOnBluesky, which goes straight to the
 * app the account picked. Drawn by screens/bluesky/AppSheet.jsx.
 */
export function openBskyApps(target = null, { onOpened = null } = {}) {
  return openOverlay('bskyApps', { target, onOpened })
}

/**
 * Search and commands (D-49, P24): find a tracker, a page or a person, log,
 * or make something, from anywhere in the signed-in app. One at a time: a
 * second call while one is open returns it. `query` is what it opens
 * searching for. Drawn by screens/palette/Palette.jsx.
 */
export function openPalette({ query = '' } = {}) {
  return findOverlay('palette') || openOverlay('palette', { query })
}

/** The keyboard shortcuts, listed (D-49). Drawn by screens/palette/ShortcutsSheet.jsx. */
export function openShortcuts() {
  return findOverlay('shortcuts') || openOverlay('shortcuts')
}

/**
 * Send feedback, or edit a piece of your own (`uri`): the form of the
 * feedback board (D-61), from anywhere. Drawn by
 * screens/feedback/FeedbackSheet.jsx.
 */
export function openFeedbackForm({ uri = null } = {}) {
  return openOverlay('feedback', { uri })
}

/** New area, from anywhere (D-27's sheet, screens/trackers/NewArea.jsx, which opens the area it makes). */
export function openNewArea() {
  return openOverlay('newArea')
}

/** New board, from anywhere (screens/boards/BoardSheets.jsx#BoardNameSheet); the board it makes opens on Trackers. */
export function openNewBoard() {
  return openOverlay('newBoard')
}

/**
 * Before a tracker is copied (Track this too, Duplicate): a health one, or a
 * workout with heart rate, has no default for who can see it, so this asks
 * (D-35). `starts` is what the copy would be unasked, `action` the button's
 * words. Resolves to copyTracker's answers, `{ visibility, heart }`, at once
 * when there is nothing to ask, and to null when it was put away. Drawn by
 * screens/shared/WhoCanSeeSheet.jsx.
 */
export function askWhoCanSee(record, { name, starts, action }) {
  const asks = healthAsks(record, starts)
  if (!asks.tracker && !asks.heart) return Promise.resolve({ visibility: starts })
  return new Promise((answer) => openOverlay('who', { name, asks, starts, action, answer }))
}

/**
 * The kinds that act as the account (they post, log, report, import or
 * switch as you): signed out (a public page, D-22) OverlayHost closes one at
 * once.
 */
export const OVERLAY_NEEDS_ACCOUNT = Object.freeze(['compose', 'log', 'add', 'report', 'moderate', 'import', 'accounts', 'library', 'support', 'who', 'palette', 'newArea', 'newBoard', 'feedback', 'invite', 'referral'])

/**
 * The newest open overlay of `kind` whose payload `same(payload)` accepts
 * and whose id isn't in `taken` (a Set of ids other sheets have claimed),
 * else null: how a sheet drawn without its id finds its own overlay
 * (hooks/useLogSheetBusy.js, hooks/useWorkoutImport.js).
 */
export function findOverlay(kind, same = () => true, { taken = null, s = state } = {}) {
  const open = s.open.filter((o) => o.kind === kind && !(taken && taken.has(o.id)))
  for (let i = open.length - 1; i >= 0; i--) if (same(open[i].payload || {})) return open[i].id
  return null
}

/** Close one overlay (no-op when it is already gone). */
export function closeOverlay(id) {
  if (!state.open.some((o) => o.id === id)) return
  emit({ ...state, open: state.open.filter((o) => o.id !== id) })
}

/** Close everything (sign-out). */
export function closeAllOverlays() {
  if (!state.open.length && !state.held.length) return
  emit({ open: [], held: [] })
}

/** An overlay holds a draft a reload would lose. */
export function setOverlayBusy(id, busy = true) {
  const o = state.open.find((x) => x.id === id)
  if (!o || o.busy === !!busy) return
  emit({ ...state, open: state.open.map((x) => (x.id === id ? { ...x, busy: !!busy } : x)) })
}

/** Is any open overlay holding a draft? */
export function overlaysBusy(s = state) {
  return s.open.some((o) => o.busy)
}

/* ---- the composer hand-off ---- */

/**
 * Should a composer payload wait instead of opening? While the check-in
 * cards are on screen (`/check-in/:id`, not its `/done` summary) and while
 * any other overlay is open. Pure: (pathname, overlay state).
 */
export function holdsCompose(pathname, s = state) {
  const p = `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}`
  if (/^\/check-in\/[^/]+$/.test(p)) return true
  return s.open.length > 0
}

/** Queue a composer payload; OverlayHost opens it when nothing holds it. */
export function holdOverlay(kind, payload = null) {
  const id = `ov${++seq}`
  emit({ ...state, held: [...state.held, { id, kind, payload }] })
  return id
}

/** Move the oldest held overlay to open (OverlayHost calls this when nothing holds it). */
export function releaseHeld() {
  if (!state.held.length) return null
  const [first, ...rest] = state.held
  emit({ open: [...state.open, { ...first, busy: false }], held: rest })
  return first.id
}

/**
 * The handler the root registers with state/uiStore.js: every composer
 * request is queued, and OverlayHost opens it at the first moment nothing
 * holds it (often at once).
 */
export function composeHandler(payload) {
  holdOverlay('compose', payload || {})
}

/** The handler the root registers for state/uiStore.js#askToLeave: LeaveSheet asks, and its answer comes back. */
export const leaveHandler = (unkept) => new Promise((answer) => openOverlay('leave', { unkept, answer }))
