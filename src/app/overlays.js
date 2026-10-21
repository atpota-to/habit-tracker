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
// sheet) and 'report' (openReport). All three act as the account, so signed
// out (a public page, D-22) OverlayHost closes one at once. A group's members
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
// root defers a pending app update while any is busy (data-map §5.5).

import { useSyncExternalStore } from 'react'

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
 * Report a person, a tracker, an entry, a reply or a challenge (data-map
 * §6.15). `target` is { type: 'account'|'tracker'|'entry'|'comment'|'challenge',
 * did, uri?, collection?, handle?, name?, trackerName? }. Drawn by
 * screens/moderation/ReportSheet.jsx.
 */
export function openReport(target) {
  return openOverlay('report', { target })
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
