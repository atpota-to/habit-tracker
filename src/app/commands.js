// Commands (D-49, P24; spec §6 "Search and commands", §8 "Keys"): what a
// picked item of Search and commands does, and the keys that do the same
// without it. utils/palette.js says WHAT an item runs, as data; this file is
// the one place that turns that into a call, so the palette, the G keys and a
// tracker page's keys all go through the app's own movers and sheets, and
// nothing here writes to the account itself.
//
//   runCommand(run)            a palette item's `run` → the page, sheet,
//                              clock or theme it names; false when it named nothing
//   pageOf(location, parsed, trackers)   the palette's `page`: the path, and
//                              the tracker of yours whose page it is
//   trackerBindings(tracker, { suffix })   a tracker page's keys: L, E, H
//
// Only the palette and a tracker's page import this file, both loaded when
// they are needed: the shell's own keys (G then a letter, nav.js#goBindings)
// are kept out of it, so the app's first file doesn't carry what a log or a
// library sheet needs to be refused.
//
// A command never acts for an account that is being deleted: the gate holds
// the whole app then (gate.js#phaseHolds), the shell and its keys with it,
// and the store's own actions ask deletionStore.js#mayWrite (rule 17).
import { recordUri } from '../utils/permalinks.js'
import { refusalFor } from '../utils/trackerPageLog.js'
import { libraryOf } from '../utils/library.js'
import { isReadOnly } from '../utils/limits.js'
import { startClockWithToast, stopClockWithToast } from '../hooks/useTrackerClock.js'
import { getTrackerState, savePreferences } from '../state/trackerStore.js'
import { setTheme } from './theme.js'
import { go, goPlace, openProfile, openTrackerHistory, openTrackerSettings, recordKind } from './nav.js'
import { openAccounts, openFeedbackForm, openLibrarySheet, openLogSheet, openNewArea, openNewBoard, openShortcuts } from './overlays.js'

const OVERLAYS = {
  log: (run) => openLogSheet(run.uri || null),
  library: (run) => openLibrarySheet(run.uri),
  newArea: () => openNewArea(),
  newBoard: () => openNewBoard(),
  shortcuts: () => openShortcuts(),
  accounts: () => openAccounts(),
  feedback: () => openFeedbackForm(),
}

const trackerByUri = (uri) => (getTrackerState().trackers || []).find((t) => t.uri === uri) || null

/** Run a palette item's descriptor (utils/palette.js). Returns false when there was nothing to do. */
export function runCommand(run) {
  if (!run) return false
  // A page under You is told where it was opened from, as the movers tell it
  // (nav.js#goPlace), unless the item brings a state of its own.
  if (typeof run.go === 'string') return run.state ? go(run.go, { state: run.state }) : goPlace(run.go)
  if (run.overlay) {
    const open = OVERLAYS[run.overlay]
    if (!open) return false
    open(run)
    return true
  }
  if (run.clock === 'stop') {
    void stopClockWithToast()
    return true
  }
  if (run.clock === 'start') {
    const tracker = trackerByUri(run.uri)
    if (!tracker) return false
    void startClockWithToast(tracker)
    return true
  }
  if (run.theme) {
    // As Settings' Theme row: painted now, and written so every device follows.
    setTheme(run.theme)
    savePreferences({ theme: run.theme }).catch(() => {})
    return true
  }
  if (run.profile) return openProfile(run.profile, { hint: run.hint })
  return false
}

/**
 * Where the palette was opened: `{ path, tracker }`. `tracker` is the at-uri
 * of the tracker whose page (or history, or settings) this is, when it is
 * one of yours; someone else's tracker has no commands.
 */
export function pageOf(location, parsed, trackers = []) {
  const path = `${location?.pathname || ''}${location?.search || ''}`
  if (!parsed || (parsed.kind !== 'record' && parsed.kind !== 'record-edit') || recordKind(parsed.nsid) !== 'tracker') return { path, tracker: null }
  const uri = recordUri(parsed.actor, parsed.nsid, parsed.rkey, parsed.space)
  // A handle in the address names the same record as its DID: match by the record.
  const own = (trackers || []).find((t) => t.uri === uri) || (trackers || []).find((t) => t.uri?.endsWith(`/${parsed.nsid}/${parsed.rkey}`) && !parsed.space)
  return { path, tracker: own?.uri || null }
}

/**
 * A tracker page's own keys (spec §8; utils/shortcuts.js#TRACKER_KEYS): L
 * logs it (Books, Films and Coffee through their sheet), E opens its settings, H
 * its history. L passes to the shell's, the picker, for a tracker that
 * takes no log by hand (a project, one that logs itself, an archived one).
 */
export function trackerBindings(tracker, { suffix = null } = {}) {
  if (!tracker?.uri) return {}
  return {
    l: () => {
      if (libraryOf(tracker) && !isReadOnly(tracker)) return void openLibrarySheet(tracker.uri)
      if (refusalFor(tracker)) return false
      return void openLogSheet(tracker.uri)
    },
    e: () => void openTrackerSettings(tracker.uri),
    // Already on its history: the key is the page's, and does nothing more.
    h: () => (suffix === 'history' ? undefined : void openTrackerHistory(tracker.uri)),
  }
}
