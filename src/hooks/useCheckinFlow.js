// The check-in flow's state and writes (plan P3.4 to P3.6; spec §2.2, §5,
// §8; decisions D-2, D-19, D-21). screens/checkin/Checkin.jsx draws it.
//
//   const flow = useCheckinFlow(id, { initial, onDone, onSummary })
//
// - Opens the right occurrence once this session's first load has landed
//   (utils/checkinFlow.js#resolveOccurrence: resume, start with the n from
//   utils/checkin.js, the catch-up, Later leftovers), or says why not.
//   Offline it opens from the snapshot; the store merges the occurrence with
//   the PDS copy when it syncs (utils/checkinFlowMerge.js), so a stale start
//   can't erase another device's check-in.
// - Shows one card at a time: the head of the queue (queueFor: answered,
//   skipped, archived and outside-logged left out, Later at the end), or a
//   card you went Back to (`view`), whose answer stays until you change it.
// - Writes every answer through the store's own logging action for its kind
//   (data-map §2.2) and then the occurrence (answerOccurrence, with the entry
//   rkeys of the appending substrates, D-19); the real no is
//   skipOccurrence and writes no entry (D-2); "No, not today" on a yes/no is
//   a recorded 0 (D-21); Later stays on this device. A changed answer is
//   edited in place with the §2.3 calls (editDay, editListEntry, editRow,
//   editTimeEntry), so the entry keeps its URI, note, createdAt and
//   visibility. An amount is always the day's total (spec §5).
// - Links what happened elsewhere (D-19): a clock started on a card and
//   stopped anywhere, a game played on its page that day, a workout
//   imported from a file that day (P8.6: so the summary draws its route and
//   the card isn't asked again, inviting the run twice).
// - Keeps the last action as an undo plan: Undo reverts the entry write (the
//   day's previous entry put back, appended entries deleted, an edit put
//   back, a clock just started cancelled and the one it stopped restored, a
//   step un-ticked) and the occurrence, and shows that card again. The plan
//   of the answer that ends the flow rides to the summary, whose Undo comes
//   back here with it (`initial.undo`).
// - Finishes the occurrence when nothing is left but the cards put off in
//   this visit, then calls onDone(rkey, { last }) (the screen goes to the
//   summary).
//
// Everything that decides words or order is pure, in utils/checkinFlow.js.

import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import {
  useTrackers,
  occurrenceByRkey,
  startOccurrence,
  answerOccurrence,
  skipOccurrence,
  unanswerOccurrence,
  finishOccurrence,
  trackerByUri,
  entriesFor,
  logNumber,
  clearDay,
  editDay,
  restoreEntry,
  addListEntry,
  editListEntry,
  deleteListEntry,
  addRow,
  editRow,
  deleteRow,
  privatePartSpace,
  addTimeEntry,
  editTimeEntry,
  deleteTimeEntry,
  startClock,
  stopClock,
  cancelClock,
  restoreClock,
  setClockNote,
  toggleMilestone,
  getTrackerState,
  refresh,
  useCheckinsKnown,
} from '../state/trackerStore.js'
import { useCheckinDevice, deviceSettingsFor, laterFor, letGoSet, setLater } from '../state/checkinDevice.js'
import { letGoContext } from '../utils/homeLetGo.js'
import { useSync } from '../state/syncStore.js'
import { substrateOf } from '../constants/kinds.js'
import { toStored } from '../utils/scale.js'
import { isMeasured } from '../utils/figures.js'
import { typedToStored } from '../utils/figureHelpers.js'
import { privateInputLocks } from '../utils/fieldPrivacy.js'
import { lockedOnce } from '../utils/rowLocks.js'
import { isWorkout } from '../utils/workout.js'
import { dayKey, isPaused, normalizeSchedule, readOccurrence } from '../utils/checkin.js'
import { useMinute } from './useMinute.js'
import {
  answerReading,
  cardKindFor,
  clockOnCard,
  dayEntry,
  dayWord,
  claimedOn,
  gameSessionOn,
  importedRowsOn,
  lastSessionBefore,
  noLabelFor,
  occurrenceEntries,
  resolveOccurrence,
  rowChanges,
  sequenceFor,
  sessionTimesFor,
  takesNote,
} from '../utils/checkinFlow.js'

// Online, the flow waits for this session's first load before it opens an
// occurrence (a snapshot can be hours old). This only caps the wait on a
// network that hangs: past it, the snapshot is used, and the merge on sync
// keeps another device's answers.
const LOAD_WAIT_MS = 8000

const NUMBER_KINDS = ['rating', 'amount', 'count', 'yesno']
const nameOf = (t) => String(t?.value?.name || '').trim() || 'This tracker'
const lowerFirst = (s) => (/^[A-Z][a-z]/.test(s) ? s[0].toLowerCase() + s.slice(1) : s)
const rkeyOfUri = (uri) => (typeof uri === 'string' ? uri.slice(uri.lastIndexOf('/') + 1) : '')

// Delete one entry with its substrate's own action (data-map §2.3). Resolves to
// what went: a number's whole day, another app's record of it too (D-59).
async function removeEntry(t, e, date) {
  const sub = substrateOf(t)
  if (sub === 'number') return clearDay(t, e?.value?.date || date)
  if (sub === 'time') await deleteTimeEntry(t, e)
  else if (sub === 'list') await deleteListEntry(t, e)
  else if (sub === 'dataset') await deleteRow(t, e)
  return [e]
}

const NO_URIS = []
const liveEntry = (uri, rkey) => entriesFor(uri).find((e) => e.rkey === rkey) || null
const emptyBefore = { answered: false, skipped: false, entries: [], day: [] }

export function useCheckinFlow(id, { initial = null, onDone, onSummary } = {}) {
  const st = useTrackers()
  const checkinsKnown = useCheckinsKnown()
  const device = useCheckinDevice()
  const sync = useSync()
  const now = useMinute()

  const checkin = useMemo(() => (st.checkins?.value?.checkins || []).find((c) => c?.id === id) || null, [st.checkins, id])

  const [phase, setPhase] = useState('loading') // loading | unloaded | unread | missing | empty | none | ready | lost
  const phaseRef = useRef(phase)
  phaseRef.current = phase
  const [none, setNone] = useState(null)
  const [rkey, setRkey] = useState(null)
  const [view, setView] = useState(initial?.card || null)
  const [last, setLast] = useState(null) // { kind: 'answer' | 'skip' | 'later', uri, plan, undoable }
  const [sessionLater, setSessionLater] = useState([])
  const [notes, setNotes] = useState({}) // notes written before the answer, by tracker uri
  const [busy, setBusy] = useState(false)
  const busyRef = useRef(false)
  const resolved = useRef(false)
  const resolvedAt = useRef(null)
  const startedHere = useRef(false)
  const finishing = useRef(false)
  const returnCard = useRef(initial?.from === 'summary' ? initial?.card || null : null)
  const [waited, setWaited] = useState(false)

  useEffect(() => {
    const t = setTimeout(() => setWaited(true), LOAD_WAIT_MS)
    return () => clearTimeout(t)
  }, [])

  const ready = st.status === 'ready'
  const settled = !!st.settledAt || sync.online === false || waited
  // Ranked as Home and the sidebar rank: last night's occurrence let go on
  // this device (D1b) reads as finished, so Start opens tonight's.
  const ctxFor = useCallback(
    (s) => ({
      device: deviceSettingsFor(id),
      ...letGoContext({ records: s.checkinRecords, laterFor, letGo: letGoSet(), now: new Date() }),
      trackers: s.trackers,
      entriesByTracker: s.entriesByTracker,
      pausedUntil: s.checkins?.value?.pausedUntil,
      pauses: s.checkins?.value?.pauses,
    }),
    [id],
  )

  // The first load failed with nothing cached (the store's 'error', which
  // the gate lets through): nothing to open, so say so rather than wait.
  // Try again (`retry`) loads again, and the open effect below opens the
  // occurrence once a load lands.
  useEffect(() => {
    if (phase === 'loading' && st.status === 'error') setPhase('unloaded')
  }, [phase, st.status])

  // Opened from a snapshot that didn't have this check-in (or its trackers)
  // yet: look again when a load lands.
  useEffect(() => {
    if ((phase === 'missing' || phase === 'empty') && st.settledAt && st.settledAt !== resolvedAt.current) {
      resolved.current = false
      setPhase('loading')
    }
  }, [phase, st.settledAt])
  // The check-ins record unread: open once a load reads it (a load that
  // can't leaves the not-loaded card as it is).
  useEffect(() => {
    if (phase === 'unread' && (checkinsKnown || checkin)) {
      resolved.current = false
      setPhase('loading')
    }
  }, [phase, checkinsKnown, checkin])

  // Open the occurrence, once.
  useEffect(() => {
    if (resolved.current || !ready || !settled) return
    resolved.current = true
    resolvedAt.current = getTrackerState().settledAt
    // No such check-in, or a record this device couldn't read (a load whose
    // check-ins read failed, a snapshot from before one landed): only a
    // record that was read can say it isn't there.
    if (!checkin) {
      setPhase(checkinsKnown ? 'missing' : 'unread')
      return
    }
    const s = getTrackerState()
    const ctx = ctxFor(s)
    if (!sequenceFor(checkin, null, s.trackers, s.entriesByTracker, [], dayKey(new Date())).length && !initial?.rkey) {
      setPhase('empty')
      return
    }
    if (initial?.rkey && occurrenceByRkey(initial.rkey)) {
      setRkey(initial.rkey)
      setPhase('ready')
      return
    }
    const at = new Date()
    const r = resolveOccurrence(checkin, at, ctx)
    if (r.action === 'resume') {
      setRkey(r.rkey)
      setPhase('ready')
    } else if (r.action === 'start') {
      startedHere.current = true
      startOccurrence(id, r.date, r.n).then((rec) => {
        if (rec) {
          setRkey(rec.rkey)
          setPhase('ready')
        } else {
          setNone({ next: null, paused: false, logged: false })
          setPhase('none')
        }
      })
    } else if (r.action === 'summary') {
      onSummary?.(r.rkey)
    } else {
      setNone({ next: r.next, paused: isPaused(checkin, at, ctx.pausedUntil), logged: !!r.logged })
      setPhase('none')
    }
  }, [ready, settled, checkin, checkinsKnown, id, initial, ctxFor, onSummary, phase])

  const occ = rkey ? st.checkinRecords.find((r) => r.rkey === rkey) || null : null
  const occValue = readOccurrence(occ)

  // The occurrence was here and is gone: the server turned its write down
  // for good (a 4xx: the outbox drops it, says so and reloads). A load never
  // drops it otherwise (the store lays local writes over what it reads), so
  // say it couldn't be saved instead of waiting on nothing. Try again
  // (`retry`) opens it afresh; it is never retried by itself, so a write the
  // server keeps refusing can't loop.
  const hadOcc = useRef(false)
  useEffect(() => {
    if (phase !== 'ready' || !rkey) return
    if (occ) hadOcc.current = true
    else if (hadOcc.current && st.status === 'ready') {
      hadOcc.current = false
      setRkey(null)
      setPhase('lost')
    }
  }, [phase, rkey, occ, st.status])
  // Returns a promise that settles when it is done (the screen's Try again
  // is busy until then).
  const retry = useCallback(() => {
    // Not loaded (the first load failed, or the check-ins record couldn't be
    // read): read again. The card stays up meanwhile; a load that lands opens
    // the occurrence (the effects above), one that fails leaves the card.
    if (phaseRef.current === 'unloaded' || phaseRef.current === 'unread') return Promise.resolve(refresh()).catch(() => {})
    resolved.current = false
    startedHere.current = false
    finishing.current = false
    setView(null)
    setLast(null)
    setPhase('loading')
    return Promise.resolve()
  }, [])
  const date = occValue?.date || null
  const today = dayKey(now)
  // Later on this device for this occurrence's day (the snapshot `device`
  // changes on every write, so the list stays current and stable between).
  const laterList = useMemo(() => (date ? laterFor(id, date) : NO_URIS), [device, id, date])

  const sequence = useMemo(
    () => (checkin && occ ? sequenceFor(checkin, occ, st.trackers, st.entriesByTracker, laterList, date) : []),
    [checkin, occ, st.trackers, st.entriesByTracker, laterList, date],
  )
  const head = sequence.find((x) => x.status === 'ask' && !sessionLater.includes(x.uri)) || null
  const viewed = view ? sequence.find((x) => x.uri === view) || null : null
  const current = viewed || head
  const index = current ? sequence.indexOf(current) : -1
  const reviewing = !!current && current.status !== 'ask'
  const nextAsk = current ? sequence.slice(index + 1).find((x) => x.status === 'ask' && !sessionLater.includes(x.uri)) || null : null

  const progress = useMemo(() => {
    if (!sequence.length) return null
    return {
      total: sequence.length,
      current: Math.max(1, index + 1 || sequence.filter((x) => x.status !== 'ask').length),
      states: sequence.map((x) => (x.status === 'ask' ? 'todo' : 'done')),
    }
  }, [sequence, index])

  // Coming back to an occurrence already under way: the strip offers the
  // last answer written in it (DD2 "Stretch: done · Undo"), found by its
  // entries' times. Its undo assumes the day was empty before, which holds
  // for every card but a count (asked again after a log outside the
  // check-in), so a count's strip has no Undo.
  const seeded = useRef(false)
  useEffect(() => {
    if (seeded.current || phase !== 'ready' || !occ) return
    seeded.current = true
    // A card reopened from the summary is about that card alone, and an
    // occurrence already finished (Later cards, last night's catch-up) has
    // no answer that is still "the last one".
    if (last || returnCard.current || initial?.undo || occValue?.finished) return
    const started = Date.parse(occValue?.startedAt || '') || 0
    let best = null
    for (const x of sequence) {
      if (x.status !== 'answered') continue
      const es = occurrenceEntries(occ, x.tracker, st.entriesByTracker[x.uri] || [])
      // A workout imported from a file and linked (below) was never written
      // here: its Undo would delete the import.
      if (substrateOf(x.tracker) !== 'number' && es.some((e) => e?.value?.auto === true)) continue
      const at = Math.max(0, ...es.map((e) => Date.parse(e.value?.createdAt || '') || 0))
      if (!at || at < started) continue
      if (!best || at > best.at) best = { x, at, es }
    }
    if (!best) return
    const number = substrateOf(best.x.tracker) === 'number'
    const kind = cardKindFor(best.x.tracker)
    setLast({
      kind: 'answer',
      uri: best.x.uri,
      plan: { uri: best.x.uri, before: emptyBefore, added: number ? [] : best.es.map((e) => e.rkey), edited: [], removed: [], number, clock: false, stopped: null, milestone: null },
      undoable: kind !== 'count',
    })
  }, [phase, occ, occValue, sequence, last, st.entriesByTracker, initial])

  // What happened elsewhere, linked to this occurrence (D-19): a session of a
  // clock started on a card (it may have been stopped from the running-clock
  // strip or another device), a game played on its page that day, and the
  // workouts imported from a file that day (P8.6: `auto` rows, never an
  // archive's `backfill`; every one no other occurrence of the day lists,
  // oldest first, as the card's own rows would be). A workout logged by hand
  // on its page is left to the card, as before.
  const linked = useRef(new Set())
  useEffect(() => {
    if (phase !== 'ready' || !occ || !rkey || busy) return
    const listed = new Set(occValue.entries.map(rkeyOfUri))
    const claimed = claimedOn(st.checkinRecords, id, date, { except: rkey })
    for (const x of sequence) {
      const kind = cardKindFor(x.tracker)
      const es = st.entriesByTracker[x.uri] || []
      let found = []
      if (kind === 'time' && x.status === 'answered') {
        const mine = occurrenceEntries(occ, x.tracker, es)
        if (mine.length === 1 && !listed.has(mine[0].rkey)) found = [mine[0]]
      } else if (kind === 'game' && x.status === 'ask') {
        const e = gameSessionOn(es, date, { exclude: claimed })
        if (e) found = [e]
      } else if (kind === 'workout' && x.status === 'ask' && isWorkout(x.tracker)) {
        // One import answers one check-in: any occurrence that day listing
        // it (another check-in asking this tracker too) keeps it.
        const skip = new Set([...claimed, ...listed])
        for (const r of st.checkinRecords) {
          const o = readOccurrence(r)
          if (o && o.date === date && r.rkey !== rkey) for (const u of o.entries) skip.add(rkeyOfUri(u))
        }
        found = importedRowsOn(es, date, { exclude: skip })
      }
      for (const e of found) {
        const key = `${x.uri}|${e.rkey}`
        if (linked.current.has(key)) continue
        linked.current.add(key)
        answerOccurrence(rkey, x.uri, { entryRkey: e.rkey })
      }
    }
  }, [phase, occ, occValue, rkey, busy, sequence, st.entriesByTracker, st.checkinRecords, id, date])

  // The last action as it rides to the summary (its Undo comes back here
  // with it), read from the store at the time.
  const lastRef = useRef(null)
  lastRef.current = last
  const carryFor = useCallback(
    (l, reopen) => {
      if (!l || !l.undoable || l.kind === 'later') return null
      const s = getTrackerState()
      const o = s.checkinRecords.find((r) => r.rkey === rkey) || null
      const d = readOccurrence(o)?.date || null
      const words = stripOf(l, s, o, d, dayKey(new Date()), [])
      return words ? { ...l, text: words.text, name: words.name, reopen } : null
    },
    [rkey],
  )

  // Finish when only the cards put off in this visit are left.
  useEffect(() => {
    if (phase !== 'ready' || !occ || busy || finishing.current || viewed || head) return
    finishing.current = true
    const o = readOccurrence(occ)
    const done = sequence.filter((x) => x.status !== 'ask').length
    const touched = o.answered.length + o.skipped.length > 0
    // An anytime or count occurrence started in this visit with nothing
    // answered in it is no check-in (resolveOccurrence already won't start
    // one with nothing to ask).
    const kind = normalizeSchedule(checkin?.schedule).kind
    const finish = done > 0 && (touched || !(startedHere.current && (kind === 'anytime' || kind === 'count')))
    const carry = carryFor(lastRef.current, finish && !o.finished)
    ;(async () => {
      if (finish) await finishOccurrence(occ.rkey)
      onDone?.(occ.rkey, { last: carry })
    })()
  }, [phase, occ, busy, viewed, head, sequence, onDone, checkin, carryFor])

  const run = useCallback(async (fn) => {
    if (busyRef.current) return null
    busyRef.current = true
    setBusy(true)
    try {
      return await fn()
    } finally {
      busyRef.current = false
      setBusy(false)
    }
  }, [])

  // After an action on `uri` (`l`, the action just taken, if any): back to
  // the head of the queue (or to the summary, when the card was reopened
  // from it).
  const moveOn = useCallback(
    (uri, l = null) => {
      if (returnCard.current && uri === returnCard.current) {
        returnCard.current = null
        onDone?.(rkey, { last: carryFor(l, false) })
        return
      }
      setView(null)
    },
    [onDone, rkey, carryFor],
  )

  const beforeOf = (item) => {
    const o = readOccurrence(occurrenceByRkey(rkey))
    return {
      answered: !!o?.answered.includes(item.uri),
      skipped: !!o?.skipped.includes(item.uri),
      entries: occurrenceEntries(occurrenceByRkey(rkey), trackerByUri(item.uri) || item.tracker, entriesFor(item.uri)),
      // A number's day as it stood: one record, or more where another app wrote it too.
      day: entriesFor(item.uri).filter((e) => e?.value?.date === date),
    }
  }

  const dropNote = (uri) =>
    setNotes((n) => {
      if (!(uri in n)) return n
      const { [uri]: _, ...rest } = n
      return rest
    })

  // Write an answer: `write(tracker, before)` resolves { ok, added?, edited?,
  // removed?, clock?, stopped?, milestone?, undoable? }: `added` the rkeys of
  // entries it created (listed on the occurrence), `edited` the entries it
  // changed in place as they were, `removed` the ones it deleted.
  const commit = useCallback(
    (item, write) =>
      run(async () => {
        const t = trackerByUri(item.uri) || item.tracker
        if (!t || !rkey) return null
        const number = substrateOf(t) === 'number'
        const before = beforeOf(item)
        const res = await write(t, before)
        if (!res?.ok) return null
        const added = res.added || []
        if (added.length) for (const rk of added) await answerOccurrence(rkey, t.uri, { entryRkey: rk })
        else if (!before.answered) await answerOccurrence(rkey, t.uri)
        const plan = {
          uri: t.uri,
          before,
          added,
          edited: res.edited || [],
          removed: res.removed || [],
          number,
          clock: !!res.clock,
          stopped: res.stopped || null,
          milestone: res.milestone || null,
        }
        const l = { kind: 'answer', uri: t.uri, plan, undoable: res.undoable !== false }
        setLast(l)
        dropNote(t.uri)
        moveOn(t.uri, l)
        return plan
      }),
    // beforeOf reads the store at call time.
    [run, rkey, date, moveOn],
  )

  const pendingNote = (uri) => (String(notes[uri] || '').trim() ? String(notes[uri]).trim() : undefined)

  /**
   * Answer the card for `item`. `payload` by kind:
   *   rating, amount, count: { value } (a real number); yesno: { value: 1 | 0 }
   *     a measured amount's value is a display number (km or miles), with
   *     `stored` when it is a figure the card offered as it was (its start,
   *     a pick): that integer is written as it is
   *   note: { text }; choice: { choice }; workout: { rows: fields[][] }
   *   time: { seconds, category } | { start: true, category } | { stop: true }
   *   project: { milestoneId }
   * An amount of 0 is refused: the no on an amount is the real no (D-2).
   */
  const answer = useCallback(
    (item, payload = {}) => {
      const kind = cardKindFor(item.tracker)
      const note = pendingNote(item.uri)
      if (kind === 'amount' && !(Number(payload.value) > 0)) return Promise.resolve(null)
      return commit(item, async (t, before) => {
        const editing = before.answered && before.entries.length > 0
        if (NUMBER_KINDS.includes(kind)) {
          const prev = before.entries[0] || dayEntry(entriesFor(t.uri), date)
          // A measured amount: the figure the card offered, else the typed
          // display number in the base unit (the day's own value, saved as
          // it read, keeps its stored integer).
          const value = Number.isInteger(payload.stored)
            ? payload.stored
            : kind === 'amount' && isMeasured(t)
              ? typedToStored(t, Number(payload.value) || 0, { seeds: prev && Number.isInteger(Number(prev.value?.value)) ? [{ stored: Number(prev.value.value) }] : [] })
              : toStored(Number(payload.value) || 0, t.value?.scale || 0)
          // The day's total, never a delta (spec §5): a day already logged is
          // rewritten in place (keeping createdAt and its own visibility),
          // an empty one is logged.
          const res = prev ? await editDay(t, date, value, note !== undefined ? { note } : {}) : await logNumber(t, value, { op: 'set', date, note })
          return { ok: !!res?.ok }
        }
        if (kind === 'note' || kind === 'choice') {
          const change = kind === 'note' ? { text: payload.text } : { choice: payload.choice }
          if (editing) {
            const e = before.entries[before.entries.length - 1]
            const res = await editListEntry(t, e, change)
            return { ok: !!res?.ok, edited: res?.ok ? [e] : [] }
          }
          const res = await addListEntry(t, kind === 'note' ? { text: payload.text, date } : { choice: payload.choice, text: note, date })
          return { ok: !!res?.ok, added: res?.rkey ? [res.rkey] : [] }
        }
        if (kind === 'workout') {
          const rows = (payload.rows || []).filter((f) => Array.isArray(f) && f.length)
          if (!rows.length) return { ok: false }
          // The rows are whole (the form's, or the last session's joined with
          // their parts): addRow and editRow split them by each column's
          // visibility. New rows where a private column can't be written here
          // carry its values once, so the store says once that it kept them out.
          const locks = privateInputLocks(t, { writable: !!privatePartSpace() })
          if (editing) {
            const ch = rowChanges(before.entries, rows)
            const edited = []
            const added = []
            const removed = []
            for (const { entry, fields } of ch.edit) if ((await editRow(t, entry, { fields }))?.ok) edited.push(entry)
            for (const fields of lockedOnce(ch.add, locks)) {
              const res = await addRow(t, { fields, date })
              if (res?.ok && res.rkey) added.push(res.rkey)
            }
            for (const e of ch.remove) {
              await deleteRow(t, e)
              removed.push(e)
            }
            return { ok: true, edited, added, removed }
          }
          const added = []
          const adds = lockedOnce(rows, locks)
          for (let i = 0; i < adds.length; i++) {
            const res = await addRow(t, { fields: adds[i], date, note: i === 0 ? note : undefined })
            if (res?.ok && res.rkey) added.push(res.rkey)
          }
          return { ok: added.length > 0, added }
        }
        if (kind === 'time') {
          if (payload.stop) {
            // Only this card's clock: its session is dated by its start, so
            // a clock started this morning never answers last night's card.
            if (!clockOnCard(getTrackerState().runningTimer, t.uri, date)) return { ok: false }
            const res = await stopClock()
            return { ok: !!res?.ok, added: res?.rkey ? [res.rkey] : [], undoable: false }
          }
          if (payload.start) {
            // A clock started now can't belong to another day.
            if (date !== dayKey(new Date())) return { ok: false }
            // Whatever clock runs is stopped by this start (another tracker's,
            // or this one's left running since another day), and its undo
            // puts that clock back.
            const was = getTrackerState().runningTimer
            const other = was ? { ...was } : null
            const prior = await startClock(t, { category: payload.category || undefined, note })
            const running = getTrackerState().runningTimer
            if (running?.trackerUri !== t.uri) return { ok: false }
            return { ok: true, clock: true, stopped: other ? { running: other, rkey: prior?.rkey || null } : null }
          }
          const secs = Math.max(0, Math.round(Number(payload.seconds) || 0))
          if (!secs) return { ok: false }
          const category = payload.category === undefined ? undefined : payload.category || ''
          if (editing) {
            const [first, ...rest] = before.entries
            const start = Date.parse(first.value?.startedAt || first.value?.createdAt || '')
            if (!Number.isFinite(start)) return { ok: false }
            const res = await editTimeEntry(t, first, { endedAt: new Date(start + secs * 1000).toISOString(), category })
            if (!res?.ok) return { ok: false }
            for (const e of rest) await deleteTimeEntry(t, e)
            return { ok: true, edited: [first], removed: rest }
          }
          const at = sessionTimesFor(date, secs, { now: new Date(), startedAt: readOccurrence(occurrenceByRkey(rkey))?.startedAt })
          if (!at) return { ok: false }
          const res = await addTimeEntry(t, {
            startedAt: at.startedAt.toISOString(),
            endedAt: at.endedAt.toISOString(),
            durationSeconds: secs,
            category: category || undefined,
            note,
          })
          return { ok: !!res?.ok, added: res?.rkey ? [res.rkey] : [] }
        }
        if (kind === 'project') {
          if (!payload.milestoneId) return { ok: false }
          const res = await toggleMilestone(t, payload.milestoneId)
          return { ok: res?.ok !== false, milestone: payload.milestoneId }
        }
        return { ok: false }
      })
    },
    [commit, date, notes, rkey],
  )

  /**
   * The real no (D-2): a skip, no entry. A card answered in this occurrence
   * loses its entry. A card logged outside the check-in has no real no (the
   * day has a value; change it here, or clear it on the tracker's page).
   */
  const skip = useCallback(
    (item) =>
      run(async () => {
        const t = trackerByUri(item.uri) || item.tracker
        if (!t || !rkey || item.status === 'logged') return
        const before = beforeOf(item)
        // The answer's entry goes first: a no beside an entry on its day
        // reads as logged (utils/checkinFlow.js#sequenceFor).
        const removed = []
        for (const e of before.answered ? before.entries : []) removed.push(...(await removeEntry(t, e, date)))
        await skipOccurrence(rkey, t.uri)
        const l = { kind: 'skip', uri: t.uri, plan: { uri: t.uri, before, removed }, undoable: true }
        setLast(l)
        // A no keeps no note.
        dropNote(t.uri)
        moveOn(t.uri, l)
      }),
    [run, rkey, date, moveOn],
  )

  /** Later: this device puts the card at the end of the queue (D-2: never stored). */
  const later = useCallback(
    (item) => {
      if (!date || busyRef.current) return
      setLater(id, date, item.uri, true)
      setSessionLater((l) => (l.includes(item.uri) ? l : [...l, item.uri]))
      const l = { kind: 'later', uri: item.uri, plan: { uri: item.uri }, undoable: true }
      setLast(l)
      moveOn(item.uri, l)
    },
    [id, date, moveOn],
  )

  // Revert one action (an undo plan). `reopen` also clears finishedAt: the
  // answer that ended the flow, undone from the summary.
  const revert = useCallback(
    async (l, { reopen = false } = {}) => {
      if (!l?.undoable || !rkey) return
      const uri = l.uri
      const t = trackerByUri(uri)
      if (l.kind === 'later') {
        setLater(id, date, uri, false)
        setSessionLater((list) => list.filter((u) => u !== uri))
        return
      }
      if (!t) return
      const p = l.plan
      await unanswerOccurrence(rkey, uri, { reopen })
      if (l.kind === 'answer') {
        if (p.number) {
          // Only what the answer wrote, then the day as it stood (a plan kept
          // in the page's history by an older build has no `day`).
          await clearDay(t, date, { own: true })
          for (const e of p.before.day || p.before.entries) await restoreEntry(t, e)
        } else {
          for (const rk of p.added || []) {
            const e = liveEntry(uri, rk)
            if (e) await removeEntry(t, e, date)
          }
          // An edit in place: the entry goes back to what it was (a delete
          // and a put on the same rkey, which the outbox folds into the put).
          for (const e of p.edited || []) {
            const cur = liveEntry(uri, e.rkey)
            if (cur) await removeEntry(t, cur, date)
            await restoreEntry(t, e)
          }
          for (const e of p.removed || []) await restoreEntry(t, e)
        }
        if (p.clock && getTrackerState().runningTimer?.trackerUri === uri) await cancelClock()
        if (p.stopped?.running) {
          // The clock this start stopped: its session out, the clock back.
          const other = trackerByUri(p.stopped.running.trackerUri)
          const e = other && p.stopped.rkey ? liveEntry(other.uri, p.stopped.rkey) : null
          if (e) await deleteTimeEntry(other, e)
          if (!getTrackerState().runningTimer) await restoreClock(p.stopped.running)
        }
        if (p.milestone) await toggleMilestone(t, p.milestone)
      } else if (l.kind === 'skip') {
        for (const e of p.removed || []) await restoreEntry(t, e)
      }
      if (p.before.answered) {
        if (p.number || !p.before.entries.length) await answerOccurrence(rkey, uri)
        else for (const e of p.before.entries) await answerOccurrence(rkey, uri, { entryRkey: e.rkey })
      } else if (p.before.skipped) await skipOccurrence(rkey, uri)
    },
    [rkey, id, date],
  )

  const undo = useCallback(
    () =>
      run(async () => {
        const l = last
        if (!l?.undoable || !rkey) return
        await revert(l)
        setLast(null)
        setView(l.uri)
      }),
    [run, last, rkey, revert],
  )

  // Undo from the summary: the plan came along, so revert it here and show
  // that card again.
  const undoneInitial = useRef(false)
  useEffect(() => {
    const l = initial?.undo
    if (undoneInitial.current || phase !== 'ready' || !rkey || !l) return
    undoneInitial.current = true
    run(async () => {
      await revert(l, { reopen: !!l.reopen })
      setView(l.uri)
    })
  }, [phase, rkey, initial, run, revert])

  const back = useCallback(() => {
    if (index <= 0) return false
    setView(sequence[index - 1].uri)
    return true
  }, [index, sequence])

  /** From a card you went back to: on to the head of the queue. */
  const next = useCallback(() => {
    if (current && returnCard.current === current.uri) {
      moveOn(current.uri)
      return
    }
    setView(null)
  }, [current, moveOn])

  /** Open any card of this occurrence (the desktop queue, the summary). */
  const show = useCallback(
    (uri) => {
      const i = sequence.findIndex((x) => x.uri === uri)
      if (i < 0) return
      setView(uri)
    },
    [sequence, index],
  )

  /** The note an answer carries (or will carry). */
  const noteOf = useCallback(
    (item) => {
      if (!item) return ''
      if (item.status === 'ask') return notes[item.uri] || ''
      const t = trackerByUri(item.uri) || item.tracker
      const es = occurrenceEntries(occ, t, entriesFor(item.uri))
      const e = substrateOf(t) === 'dataset' ? es[0] : es[es.length - 1]
      if (e) return e.value?.note || ''
      const running = getTrackerState().runningTimer
      return clockOnCard(running, item.uri, date) ? running.note || '' : ''
    },
    [notes, occ, date],
  )

  /**
   * Save a note: on an answered card it is written to the answer's entry
   * (editDay, editListEntry, editRow, editTimeEntry, or the running clock);
   * on a card not answered yet it waits and rides the answer. A card said
   * no to keeps no note (the screen doesn't offer one).
   */
  const saveNote = useCallback(
    (item, text) =>
      run(async () => {
        const body = String(text || '').trim()
        if (!item || item.status === 'skipped') return
        if (item.status === 'ask') {
          setNotes((n) => ({ ...n, [item.uri]: body }))
          return
        }
        const t = trackerByUri(item.uri) || item.tracker
        const sub = substrateOf(t)
        const es = occurrenceEntries(occurrenceByRkey(rkey), t, entriesFor(item.uri))
        if (sub === 'number') {
          const e = es[0]
          if (e) await editDay(t, e.value.date, Number(e.value.value) || 0, { note: body })
        } else if (sub === 'list') {
          const e = es[es.length - 1]
          if (e) await editListEntry(t, e, { text: body })
        } else if (sub === 'dataset') {
          if (es[0]) await editRow(t, es[0], { note: body })
        } else if (sub === 'time') {
          const e = es[es.length - 1]
          if (e) await editTimeEntry(t, e, { note: body })
          else if (clockOnCard(getTrackerState().runningTimer, t.uri, date)) await setClockNote(body)
        }
      }),
    [run, rkey, date],
  )

  // The undo strip, read from the store now (so a note or a change made
  // since shows).
  const strip = useMemo(() => stripOf(last, st, occ, date, today, sequence), [last, occ, st, sequence, date, today])

  return {
    phase,
    none,
    checkin,
    occurrence: occ,
    date,
    today,
    now,
    sequence,
    current,
    index,
    reviewing,
    nextAsk,
    progress,
    busy,
    strip,
    canBack: index > 0,
    answer,
    skip,
    later,
    undo,
    back,
    next,
    show,
    noteOf,
    saveNote,
    retry,
    pendingNotes: notes,
  }
}

/**
 * The undo strip for the last action `l`, from the store state `s`: "Mood:
 * Good", "Run: no run today", "Garden log: saved for later". { text, name,
 * undoable, noteItem } or null.
 */
function stripOf(l, s, occ, date, today, sequence) {
  if (!l) return null
  const t = (s.trackers || []).find((x) => x.uri === l.uri)
  if (!t) return null
  const kind = cardKindFor(t)
  const entries = s.entriesByTracker?.[t.uri] || []
  let words
  if (l.kind === 'later') words = 'saved for later'
  else if (l.kind === 'skip') words = lowerFirst(noLabelFor(t, kind, { day: date && today && date !== today ? dayWord(date, today) : null }) || 'Not today')
  else {
    words = answerReading(t, kind, {
      status: 'answered',
      entries: occurrenceEntries(occ, t, entries),
      allEntries: entries,
      previous: previousSession(t, occ, entries, date),
      running: clockOnCard(s.runningTimer, t.uri, date),
      date,
      today,
    }).strip
  }
  const item = sequence.find((x) => x.uri === l.uri) || { uri: l.uri, tracker: t, status: 'answered' }
  return {
    text: `${nameOf(t)}: ${words}`,
    name: nameOf(t),
    undoable: l.undoable,
    // A note can be added to an answer that wrote something that keeps one.
    noteItem: l.kind === 'answer' && (takesNote(kind) || kind === 'choice') && kind !== 'note' ? item : null,
  }
}

/** The session before this occurrence's rows (for "same as Thursday"), or null. */
export function previousSession(tracker, occ, entries, date) {
  if (substrateOf(tracker) !== 'dataset' || !date) return null
  const mine = occurrenceEntries(occ, tracker, entries).map((e) => e.rkey)
  return lastSessionBefore(entries, date, { exclude: mine })
}

export default useCheckinFlow
