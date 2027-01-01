// useWorkoutImport(trackerUri, { open, onClose }): the import sheet's state
// (screens/tracker/workout/ImportSheet.jsx; D-28 decision 4, P8.6).
//
// Files chosen are read in memory (services/routeFiles.js#readWorkoutFiles,
// a Web Worker over utils/routeParse.js) into previews: each workout's figures,
// its deterministic rkey and its route in the stored shape for the tracker's
// routes setting (fieldPrivacy.js#routeVisibility; none where a private route
// can't be saved here). The previews live in this hook's React state only:
// never localStorage, a store, the outbox, a URL or a toast. The File
// handles are kept while the sheet is open so the files are read again if
// the routes setting changes under it. Closing the sheet drops all of it.
//
// What the sheet lists is utils/workoutImport.js#importCandidates over what
// the store holds (heldEntryRkeys, this tracker's rows: "Already here" is a
// hint from this device's copy). Import writes the rows picked through
// trackerStore#importWorkouts (offline first, through the outbox). While it
// holds workouts read from files the sheet's overlay is busy
// (app/overlays.js#setOverlayBusy), so a waiting app update never reloads
// over it; the sheet finds its own overlay by kind and tracker, as the log
// sheet does (hooks/useLogSheetBusy.js).
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { findOverlay, setOverlayBusy } from '../app/overlays.js'
import { heldEntryRkeys, importWorkouts, useRouteWriteState, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { readWorkoutFiles } from '../services/routeFiles.js'
import { routeVisibility } from '../utils/fieldPrivacy.js'
import { sportOf } from '../utils/workout.js'
import { EMPTY_READS, IMPORT_NOTHING_WORDS, beginRead, finishRead, importCandidates, importRows, importedWords, readsPending } from '../utils/workoutImport.js'
import { useMinute } from './useMinute.js'
import { useReader } from './useReader.js'

const claimed = new Set()

// A tracker with nothing logged has no list in the store: the same empty one
// each time, so the files aren't compared again at every box pressed.
const NO_ROWS = Object.freeze([])

/** The sheet claims its own 'import' overlay (the newest unclaimed one for this tracker) and says when it is busy. */
function useImportBusy(trackerUri, busy) {
  const id = useRef(null)
  const uri = useRef(trackerUri)
  useEffect(() => {
    const found = findOverlay('import', (p) => (p.trackerUri ?? null) === (uri.current ?? null), { taken: claimed })
    if (!found) return undefined
    claimed.add(found)
    id.current = found
    return () => {
      setOverlayBusy(found, false)
      claimed.delete(found)
      id.current = null
    }
  }, [])
  useEffect(() => {
    if (id.current) setOverlayBusy(id.current, !!busy)
  }, [busy])
}

export function useWorkoutImport(trackerUri, { open = true, onClose = () => {} } = {}) {
  const store = useTrackers()
  const now = useMinute()
  const tracker = (trackerUri && store.trackers.find((t) => t.uri === trackerUri)) || null
  const writeState = useRouteWriteState(tracker)
  const sport = sportOf(tracker)
  // The route each preview carries: the tracker's setting, none where a
  // private route can't be saved on this device.
  const routes = writeState === 'unavailable' ? null : routeVisibility(tracker)

  const [readState, setReads] = useState(EMPTY_READS)
  const [picks, setPicks] = useState({})
  const [importing, setImporting] = useState(false)
  const [error, setError] = useState('')
  const files = useRef([])
  const latest = useRef(EMPTY_READS) // readState, ahead of the render
  const alive = useRef(true)
  useEffect(() => {
    alive.current = true
    return () => {
      alive.current = false
      files.current = []
    }
  }, [])

  const read = useCallback(
    async (list, { replace = false } = {}) => {
      if (!list.length) return
      const { state, ticket } = beginRead(latest.current, list.length, { replace })
      setReads((latest.current = state))
      setError('')
      const res = await readWorkoutFiles(list, { sport: sport?.id ?? null, routes })
      if (alive.current) setReads((latest.current = finishRead(latest.current, ticket, res)))
    },
    [sport?.id, routes],
  )

  /** Read more files (a FileList, or an array of File). */
  const choose = useCallback(
    (fileList) => {
      const list = Array.from(fileList || [])
      if (!list.length) return
      files.current = [...files.current, ...list]
      read(list)
    },
    [read],
  )

  // The routes setting changed under the sheet (another device's save, or
  // the private space answered that it can't be written): read the files
  // held again, so no preview carries a route for the old setting.
  const readFor = useRef(routes)
  useEffect(() => {
    if (readFor.current === routes) return
    readFor.current = routes
    if (files.current.length) read(files.current, { replace: true })
  }, [routes, read])

  const reads = readState.reads
  const pending = readsPending(readState)
  const rows = (tracker && store.entriesByTracker[tracker.uri]) || NO_ROWS
  const trackersByUri = useMemo(() => new Map(store.trackers.map((t) => [t.uri, t])), [store.trackers])
  const held = heldEntryRkeys()
  const reader = useReader()
  const { found, problems } = useMemo(
    () => importCandidates(tracker, reads, { held, rows, trackersByUri, now }),
    // `reader`: whose units the lines read in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [tracker, reads, held, rows, trackersByUri, now, reader],
  )
  const isChecked = (c) => !c.disabled && (picks[c.id] ?? c.checked)
  const checked = found.filter(isChecked)

  const toggle = useCallback((id, on) => setPicks((p) => ({ ...p, [id]: !!on })), [])

  const reading = pending > 0
  useImportBusy(trackerUri, open && (reading || reads.length > 0 || importing))

  const commit = useCallback(async () => {
    if (!tracker || importing || reading || writeState === 'loading') return
    const picked = found.filter((c) => !c.disabled && (picks[c.id] ?? c.checked))
    const input = importRows(tracker, picked)
    if (!input.length) return
    setImporting(true)
    setError('')
    try {
      const res = await importWorkouts(tracker, input, { now: new Date() })
      if (!alive.current) return
      // The private space hasn't answered: the sheet stays, waiting (its line says so).
      if (res?.routes === 'loading') return
      if (res?.ok && res.written?.length) {
        pushToast(importedWords(res.written.length, tracker), 'success', 2500)
        onClose()
        return
      }
      setError(IMPORT_NOTHING_WORDS)
    } catch (e) {
      if (alive.current) setError(e?.message || IMPORT_NOTHING_WORDS)
    } finally {
      if (alive.current) setImporting(false)
    }
  }, [tracker, importing, reading, writeState, found, picks, onClose])

  return {
    tracker,
    sport,
    writeState,
    routesShown: !!routes,
    found,
    problems,
    isChecked,
    checkedCount: checked.length,
    toggle,
    choose,
    reading,
    readingCount: pending,
    hasFiles: reads.length > 0 || pending > 0,
    importing,
    commit,
    error,
  }
}

export default useWorkoutImport
