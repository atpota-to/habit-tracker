import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { backfillWithFeedback, connectTracker, disconnectTracker, trackerByUri, updateTracker } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { cleanConnection, hasConnection } from '../utils/connection.js'
import {
  changesSource,
  chooseMetric,
  chooseSource,
  connectOffer,
  connectionBlocker,
  definitionChanged,
  editableConnection,
  followUnit,
  keptDays,
  metricChanged,
  shapeScale,
  sourceLocked,
} from '../utils/connectionForm.js'
import { shortDate } from '../utils/dates.js'
import { isMeasured, storedToDisplayNumber } from '../utils/figures.js'
import { fromStored, toStored } from '../utils/scale.js'
import { rescaleGoal } from '../utils/trackerForm.js'
import { mapGoalFigures } from '../utils/goalPace.js'

// The device's connection, as the store reads it (an import needs the network).
const isOnline = () => typeof navigator === 'undefined' || navigator.onLine !== false

/**
 * useConnectionEditor(tracker, { onSaved, entries }) → editing a number
 * tracker's auto-tracking connection in its settings (plan P6.9).
 *
 *   connected, connection   whether it logs itself, and the stored config
 *   offer                   { can, why } for one not connected
 *                           (connectionForm.connectOffer: not a rating, and
 *                           nothing logged by hand; 'again' when every day
 *                           it has was counted from another app)
 *   again                   offer.why === 'again': connecting it again
 *   locked                  connected and it has counted days, so where it
 *                           counts from is fixed (connectionForm.sourceLocked)
 *   editing, draft          the form's state; begin() opens it on a copy of
 *                           the stored config (conditions get row ids,
 *                           connectionForm.editableConnection) or a fresh
 *                           count; cancel() closes it
 *   setDraft(c)             what the connection form emits
 *   pickSource(c), pickMetric(m)  the form's source and metric choices; the
 *                           unit follows them until one is typed
 *   shapes                  the save also sets how it is counted (not
 *                           connected yet, a new source with nothing counted,
 *                           or another way of counting): the unit and the
 *                           precision
 *   unit, setUnit(u), scale, setScale(n)
 *   kept                    the days the save leaves as they are
 *                           (connectionForm.keptDays)
 *   scaleFixed              there are kept days, so the precision stays
 *   saveScale               the precision the save writes (shapeScale)
 *   changed                 the draft counts differently from the stored one
 *   dirty                   something here would be lost by leaving
 *   blocker                 what stops Save, in words ('' when nothing)
 *   importPast              also bring in past history on save; setImportPast(b)
 *   save()                  write how it is counted (when `shapes`) and the
 *                           cleaned connection, then start the import if
 *                           asked (it reads the config just written) and
 *                           resolve without waiting for it (`backfilling`
 *                           runs on), so focus can move to the summary;
 *                           onSaved(connection, fields) hears what was written
 *                           (a measured amount's goal re-written out of its
 *                           base unit rides `fields.goal`, D-24, and its
 *                           metrics with a target on the amount ride
 *                           `fields.metrics`, D-26; neither key when
 *                           nothing was re-written)
 *   disconnect()            stop auto-tracking; logged data stays
 *   backfill()              bring in past history now
 *   saving, backfilling     in flight
 *
 * Connecting works offline (the record rides the outbox; it starts counting
 * on the next sync); an import needs the network.
 *
 * Salvaged from the legacy `TrackerSettings.jsx#ConnectionSettings`.
 *
 * @param {object} tracker
 * @param {{ onSaved?: (connection: object, fields: object|null) => void, entries?: object[], entryCount?: number }} [opts]
 *   entries: the tracker's entries (which were counted, which kept); without
 *   them, `entryCount` days, all taken as logged by hand and kept.
 */
export function useConnectionEditor(tracker, { onSaved, entries = null, entryCount = 0 } = {}) {
  const connected = hasConnection(tracker)
  const connection = tracker?.value?.connection || null
  const count = entries ? entries.length : Number(entryCount) || 0
  const handCount = entries ? entries.filter((e) => !e?.value?.auto).length : count
  const kept = entries ? keptDays(entries, connected ? connection : null) : count
  // A measured amount (D-24) stores its base unit's scale, which means nothing
  // for the source's records: connecting it starts from whole numbers.
  const measured = isMeasured(tracker)
  const storedScale = measured ? 0 : Number(tracker?.value?.scale) || 0
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(null)
  const [importPast, setImportPast] = useState(false)
  const [saving, setSaving] = useState(false)
  const [backfilling, setBackfilling] = useState(false)
  const [unit, setUnitState] = useState('')
  const [unitTyped, setUnitTyped] = useState(false)
  const [scale, setScale] = useState(0)

  useEffect(() => {
    setEditing(false)
    setDraft(null)
    setImportPast(false)
  }, [tracker?.uri])

  const offer = useMemo(() => (connected ? { can: true, why: '' } : connectOffer(tracker, count, handCount)), [connected, tracker, count, handCount])
  const locked = connected && sourceLocked(count)

  const begin = useCallback(() => {
    setDraft(editableConnection(connection))
    // Counting records starts in the source's words, not the old unit's.
    setUnitState(connected ? tracker?.value?.unit || '' : '')
    setUnitTyped(false)
    setScale(isMeasured(tracker) ? 0 : Number(tracker?.value?.scale) || 0)
    setImportPast(false)
    setEditing(true)
  }, [connection, connected, tracker])

  const cancel = useCallback(() => {
    setEditing(false)
    setImportPast(false)
  }, [])

  const setUnit = useCallback((u) => {
    setUnitState(u)
    setUnitTyped(true)
  }, [])

  // A source or a metric chosen: the unit follows it until one is typed.
  const draftRef = useRef(draft)
  draftRef.current = draft
  const follow = useCallback(
    (next) => {
      const before = draftRef.current
      const after = next(before)
      draftRef.current = after
      setDraft(after)
      if (!unitTyped) setUnitState((u) => followUnit(u, before, after))
    },
    [unitTyped],
  )
  const pickSource = useCallback((c) => follow((d) => chooseSource(d, c)), [follow])
  const pickMetric = useCallback((m) => follow((d) => chooseMetric(d, m)), [follow])

  const backfill = useCallback(async () => {
    setBackfilling(true)
    try {
      await backfillWithFeedback(tracker)
    } finally {
      setBackfilling(false)
    }
  }, [tracker])

  const moved = connected && !!draft && changesSource(connection, draft)
  // Another way of counting takes its own unit and precision, as a first
  // connection does (the days since it was connected are counted again).
  const shapes = !connected || moved || metricChanged(connection, draft)
  const scaleFixed = kept > 0
  const saveScale = shapeScale(draft?.metric || 'count', scale, { storedScale, kept })
  const changed = !!draft && definitionChanged(connection, draft)
  const dirty = editing && (changed || importPast || (shapes && unitTyped))
  const blocker = draft ? connectionBlocker(draft) : ''

  const save = useCallback(async () => {
    const why = connectionBlocker(draft || {})
    const c = why ? null : cleanConnection(draft)
    if (!c) {
      pushToast(`${why || 'Pick where it counts from'}.`)
      return false
    }
    const alsoImport = importPast && isOnline()
    const was = connected
    const stored = connection
    // How it is counted, written with a first connection (or a new source
    // with nothing counted, or another way of counting): a number of records
    // in their own words, at the precision the kept days allow.
    let fields = shapes ? { inputMethod: 'value', unit: unit.trim(), scale: saveScale } : null
    setSaving(true)
    try {
      const cur = trackerByUri(tracker.uri) || tracker
      if (fields) {
        const v = cur.value || {}
        const patch = {}
        if ((v.inputMethod || 'value') !== fields.inputMethod) patch.inputMethod = fields.inputMethod
        if ((v.unit || '') !== fields.unit) patch.unit = fields.unit || undefined
        if ((Number(v.scale) || 0) !== fields.scale) patch.scale = fields.scale
        // A measured amount stops measuring (D-24): its figures will be the
        // source's, so what it stored in the base unit keeps the figure its
        // owner read ("20 km" a week becomes 20 a week) at the new
        // precision: the goal, the quick picks and the daily bounds.
        if (isMeasured(cur)) {
          patch.dimension = undefined
          patch.unitOverride = undefined
          const read = (stored) => toStored(storedToDisplayNumber(cur, stored, { owner: true }) ?? 0, fields.scale)
          const g = v.goal
          if (g?.type && g.basis !== 'count') {
            const goal = { ...mapGoalFigures(g, read) }
            patch.goal = goal
            fields = { ...fields, goal }
          }
          // Its metrics' targets on the amount follow the same way (D-26,
          // P8.2): a target on `value` is stored at the tracker's scale, so
          // "at least 10 km" stays 10 at the new precision. A count's target
          // (Days logged, or the amount with How 'count') is a whole number
          // of days at scale 0 and stays as it is (trackerForm's countsOnly).
          if (Array.isArray(v.metrics) && v.metrics.length) {
            let rewrote = false
            const next = v.metrics.map((m) => {
              const t = m?.goal?.targetValue
              if (m?.basis !== 'value' || m.aggregation === 'count' || t == null || !Number.isFinite(Number(t))) return m
              rewrote = true
              return { ...m, goal: { ...m.goal, targetValue: read(t) } }
            })
            if (rewrote) {
              patch.metrics = next
              fields = { ...fields, metrics: next }
            }
          }
          // An add pick is a step: it moves as a difference (a °F step is right).
          if (Array.isArray(v.presets) && v.presets.length) {
            patch.presets = v.presets.map((p) => (p?.value == null ? p : { ...p, value: p.op === 'add' ? read(p.value) - read(0) : read(p.value) }))
          }
          if (v.entry && (v.entry.min != null || v.entry.max != null)) {
            const entry = { ...v.entry }
            for (const k of ['min', 'max']) if (v.entry[k] != null && Number.isFinite(Number(v.entry[k]))) entry[k] = read(v.entry[k])
            patch.entry = entry
          }
        } else if (patch.scale !== undefined) {
          // A free amount kept at another precision: its goal (the target,
          // the checkpoints, D-30) and its metrics' targets on the amount
          // keep the figure their owner reads, at the new scale.
          const from = Number(v.scale) || 0
          const g = v.goal
          if (g?.type && g.basis !== 'count') {
            const goal = rescaleGoal(g, from, fields.scale)
            patch.goal = goal
            fields = { ...fields, goal }
          }
          if (Array.isArray(v.metrics) && v.metrics.some((m) => m?.basis === 'value' && m.aggregation !== 'count' && m?.goal?.targetValue != null)) {
            const next = v.metrics.map((m) =>
              m?.basis !== 'value' || m.aggregation === 'count' || m?.goal?.targetValue == null ? m : { ...m, goal: { ...m.goal, targetValue: toStored(fromStored(Number(m.goal.targetValue) || 0, from), fields.scale) } },
            )
            patch.metrics = next
            fields = { ...fields, metrics: next }
          }
        }
        if (Object.keys(patch).length) await updateTracker(cur, patch)
      }
      await connectTracker(trackerByUri(tracker.uri) || cur, c)
      setEditing(false)
      setImportPast(false)
      onSaved?.(c, fields)
      const since = shortDate(stored?.connectedAt)
      let words
      if (!was) words = alsoImport ? 'Connected. Bringing in past history…' : isOnline() ? 'Connected. It logs itself from now on.' : "Connected. It starts counting once you're back online."
      else if (!definitionChanged(stored, c)) words = alsoImport ? 'Saved. Bringing in past history…' : 'Saved.'
      else if (alsoImport) words = 'Saved. Counting the past again…'
      else words = since ? `Saved. It counts the new way from ${since}.` : 'Saved. It counts the new way from now on.'
      pushToast(words)
    } finally {
      setSaving(false)
    }
    // The import can read many pages: it runs on (`backfilling`) while the
    // section swaps back to its summary, so the caller moves focus now.
    if (alsoImport) void backfill()
    return true
  }, [draft, importPast, tracker, backfill, connected, connection, onSaved, shapes, unit, saveScale])

  const disconnect = useCallback(async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected. What it counted stays.')
  }, [tracker])

  return {
    connected,
    connection,
    offer,
    again: !connected && offer.why === 'again',
    locked,
    kept,
    scaleFixed,
    saveScale,
    storedScale,
    editing,
    draft,
    setDraft,
    pickSource,
    pickMetric,
    shapes,
    unit,
    setUnit,
    scale,
    setScale,
    changed,
    dirty,
    blocker,
    importPast,
    setImportPast,
    begin,
    cancel,
    save,
    disconnect,
    backfill,
    saving,
    backfilling,
  }
}

export default useConnectionEditor
