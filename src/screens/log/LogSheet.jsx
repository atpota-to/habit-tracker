// Log something (plan P3.8; spec §6 "Log something"; artboard D4b): the sheet
// for logging outside a check-in, opened from anywhere through
// app/overlays.js#openLogSheet(trackerUri, { date }) and drawn by OverlayHost
// (a sheet on a phone, a centred dialog from 1000px). With no tracker it asks
// which one first. Then: which day (Today, Yesterday or a picked day), the
// input for what it tracks, its quick picks, a note, the one privacy
// sentence, and Cancel · "Log 5.9 km". A tracker that takes nothing by hand
// (auto-tracked, archived, a project) says why.
//
// History's Edit opens it on one entry (openOverlay('log', { trackerUri,
// date, rkey, edit: true })): a number day by its date, anything else by its
// rkey. Every write is the store's, offline first (data-map §2.2, §2.3);
// only photos need the network now (useImageDrafts says so offline).
//
// A form's private column (D-26) is locked where its value can't be written
// (hooks/usePrivateInputLocks.js): its input is read only with the reason
// under it, the required check and "anything to save" skip it, a new row
// logs nothing of it, and an edit, seeded from the joined row so the owner
// sees their private values, passes it on whole for the store to keep where
// it already is.
//
// A workout (D-28, P8.5) is a form logged in its sport's words ("Log a run",
// "Log the run", "Logged a run"): its columns in the workout's order, its
// moving time one field taking h:mm:ss (read and written through
// utils/dataset.js, so the row stores whole seconds), and a time that
// doesn't read refuses the save with its reason. It asks no start time, so
// its row is a form row (addRow) like any other.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, DayPicker, Field, Icons, List, ListRow, Loading, PrivacyNote, ResponsiveSheet, RowIcon, SkeletonRow } from '../../ui'
import {
  addListEntry,
  addRow,
  addTimeEntry,
  editDay,
  editListEntry,
  editRow,
  editTimeEntry,
  logGameSession,
  logNumber,
  spaceOf,
  toggleArchive,
  useCheckinsKnown,
  usePartsState,
  useTrackers,
} from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { NEW_TRACKER_PATH, TRACKERS_PATH, trackerPath } from '../../app/nav.js'
import { useImageDrafts } from '../../hooks/useImageDrafts.js'
import { useJournalPhotos } from '../../hooks/useJournalPhotos.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { JOURNAL_LIMITS, SPACE_PHOTOS, composerBlocker, savedWords } from '../../utils/journal.js'
import JournalBody from './JournalBody.jsx'
import { useLogSheetBusy } from '../../hooks/useLogSheetBusy.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { usePrivateInputLocks } from '../../hooks/usePrivateInputLocks.js'
import { useMinute } from '../../hooks/useMinute.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { substrateOf } from '../../constants/kinds.js'
import { fromStored, toStored } from '../../utils/scale.js'
import { isMeasured, storedToDisplayNumber } from '../../utils/figures.js'
import { inputText, storedDelta, typedToStored } from '../../utils/figureHelpers.js'
import { viewerSystem } from '../../utils/units.js'
import { dayKey } from '../../utils/dates.js'
import { valuesByDate } from '../../utils/metrics.js'
import { blankDraft, draftToFields, lastSession, missingRequired, movingError, namingField, rowToDraft } from '../../utils/dataset.js'
import { sportOf } from '../../utils/workout.js'
import { heldDraft, lockedKeys, seedWith, unlockedDefs, withoutLocked } from '../../utils/rowLocks.js'
import { seedFor, sessionTimes, spanMinutes, timeLocked } from '../../utils/timeEntry.js'
import { rowReading } from '../../utils/boardTiles.js'
import { weekdayName } from '../../utils/dates.js'
import {
  amountPlan,
  dayChoiceFor,
  keptDay,
  logDateFor,
  logKindOf,
  logLabel,
  longDay,
  loggableTrackers,
  numberSavedWords,
  numberWrite,
  privacyFor,
  refusalFor,
  sheetHeading,
} from '../../utils/trackerPageLog.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { AmountBody, CountBody, FormBody, MatchBody, RatingBody, SessionBody, WorkoutBody, YesNoBody, ratingChoices } from './LogBodies.jsx'
import s from './LogSheet.module.css'

const NUMBER_KINDS = ['amount', 'count', 'rating', 'yesno']
const STORE = { logNumber, editDay }

/**
 * Why the picker has nothing to offer, when it hasn't: 'failed' (the first
 * load failed), 'unloaded' (offline, and this device has never read the
 * account), 'archived' (every tracker is put away), 'itself' (the live ones
 * log themselves or are projects), 'none' (no trackers at all); '' when
 * there is something to pick.
 */
function pickerEmpty(trackers, { failed, unloaded }) {
  if (loggableTrackers(trackers).length) return ''
  if (failed) return 'failed'
  if (unloaded) return 'unloaded'
  const live = (trackers || []).filter((t) => t?.uri && !t.value?.archivedAt)
  if (live.length) return 'itself'
  return (trackers || []).some((t) => t?.uri) ? 'archived' : 'none'
}

/** The line for an empty picker, by its reason (pickerEmpty). */
function emptyWords(reason, trackers, { online = true } = {}) {
  if (reason === 'failed') return online ? 'Your trackers didn’t load. Check the connection and try again.' : 'Your trackers didn’t load. They load when you’re back online.'
  if (reason === 'unloaded') return 'Your trackers haven’t loaded on this device yet. Connect once to load them.'
  if (reason === 'archived') {
    const one = (trackers || []).filter((t) => t?.uri).length === 1
    return `${one ? 'Your tracker is' : 'Every tracker is'} archived. Unarchive one to log it here again.`
  }
  if (reason === 'itself') {
    const live = (trackers || []).filter((t) => t?.uri && !t.value?.archivedAt)
    const projects = live.filter((t) => substrateOf(t) === 'project').length
    if (!projects) return 'Your trackers log themselves, so there’s nothing to log by hand.'
    if (projects === live.length) return 'Your projects are ticked step by step on their pages, so there’s nothing to log here.'
    return 'Your trackers log themselves, or are projects ticked on their pages, so there’s nothing to log by hand.'
  }
  return 'No tracker takes an entry by hand yet. Make one, then log it here.'
}

/**
 * The words on a form's repeat: it fills the form from the last session's
 * first row, so a session of several rows names that row ("Same as
 * Thursday’s Squat"); one row is the session ("Same as Thursday").
 */
function repeatWords(defs, last, today, sport = null) {
  const day = weekdayName(last.date || today)
  if (last.rows.length < 2) return `Same as ${day}`
  const namer = namingField(defs)
  const fv = (last.rows[0].value?.fields || []).find((x) => x.key === namer?.key)
  const name = String(fv?.text || fv?.choice || '').trim()
  return name ? `Same as ${day}’s ${name}` : `Same as ${day}’s first ${sport?.noun || 'row'}`
}

/** Words for a polite status, filled just after it mounts so they are read once (as ui/Empty's `live`). */
function Said({ words }) {
  const [said, setSaid] = useState('')
  useEffect(() => {
    const t = setTimeout(() => setSaid(words), 60)
    return () => clearTimeout(t)
  }, [words])
  return (
    <span role="status" className="sr">
      {said}
    </span>
  )
}

/**
 * The tracker picker: every tracker that takes an entry by hand. A failed
 * first load is said here (the app's toast stands aside while it is), once
 * and again after each Try again that fails (`attempt`).
 */
function Picker({ trackers, entriesByTracker, now, onPick, ready = true, empty = '', online = true, attempt = 0 }) {
  const list = loggableTrackers(trackers)
  if (empty === 'failed') {
    const words = emptyWords(empty, trackers, { online })
    return (
      <p key={attempt} className={s.error}>
        <Icons.alert size={16} />
        {words}
        <Said words={words} />
      </p>
    )
  }
  if (empty === 'unloaded') return <p className={s.line}>{emptyWords(empty, trackers)}</p>
  // The first load hasn't landed (an empty snapshot): rows will come.
  if (!list.length && !ready) {
    return (
      <Loading label="Loading your trackers">
        <SkeletonRow />
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  }
  if (!list.length) return <p className={s.line}>{emptyWords(empty, trackers)}</p>
  return (
    <List label="Trackers" className={s.pickList}>
      {list.map((t) => (
        <ListRow
          key={t.uri}
          title={t.value?.name || 'Untitled'}
          subtitle={rowReading(t, entriesByTracker[t.uri] || [], { now })}
          leading={<RowIcon color={colorIdOf(t)} icon={<TrackerGlyph tracker={t} size={22} />} />}
          onClick={() => onPick(t.uri)}
        />
      ))}
    </List>
  )
}

// The Units setting changed while the sheet was open (another device's
// choice, brought in by a resync): a measured figure held here was typed or
// seeded in the old system, so it moves to the new one through its stored
// integer rather than being saved as if typed in the new one. A figure still
// as it was offered keeps its exact stored integer (the old plan's seeds).
function seedsOf(plan) {
  if (!plan) return []
  return [
    { display: plan.initial, stored: plan.initialStored },
    ...(plan.picks || []).map((p) => ({ display: p.value, stored: p.stored })),
    ...(plan.mode === 'add' ? [] : [{ display: plan.existing, stored: plan.existingStored }]),
  ].filter((x) => x.display != null && Number.isInteger(x.stored))
}

function amountInSystem(tracker, amount, oldPlan, from, to) {
  const n = Number(amount)
  if (!Number.isFinite(n)) return amount
  const seeds = seedsOf(oldPlan)
  if (oldPlan?.mode === 'add') {
    // A delta: the difference from zero, so an affine unit (°F) moves a true step.
    const typed = inputText(tracker, n, from)
    const hit = seeds.find((x) => inputText(tracker, x.display, from) === typed)
    const stored = hit ? hit.stored : storedDelta(tracker, n, from)
    if (stored == null) return amount
    return Number(inputText(tracker, storedToDisplayNumber(tracker, stored, to) - storedToDisplayNumber(tracker, 0, to), to))
  }
  const stored = typedToStored(tracker, n, { ...from, seeds })
  if (stored == null) return amount
  return Number(inputText(tracker, storedToDisplayNumber(tracker, stored, to), to))
}

function draftInSystem(tracker, defs, draft, seed, from, to) {
  let next = null
  for (const f of defs || []) {
    const field = { field: f.key }
    if (!isMeasured(tracker, field)) continue
    const val = draft?.[f.key]
    if (String(val ?? '').trim() === '' || Number.isNaN(Number(val))) continue
    const seedFv = (seed?.value?.fields || []).find((x) => x && x.key === f.key)
    const seeds = seedFv && seedFv.value != null ? [{ stored: Number(seedFv.value) }] : []
    const stored = typedToStored(tracker, Number(val), { ...field, ...from, seeds })
    if (stored == null) continue
    next = next || { ...draft }
    next[f.key] = inputText(tracker, storedToDisplayNumber(tracker, stored, { ...field, ...to }), { ...field, ...to })
  }
  return next || draft
}

export default function LogSheet({ open, onClose, trackerUri = null, date: initialDate = null, rkey = null, edit = false }) {
  const store = useTrackers()
  const checkinsKnown = useCheckinsKnown()
  const { online } = useSync()
  const now = useMinute()
  const [uri, setUri] = useState(trackerUri)
  const tracker = uri ? store.trackers.find((t) => t.uri === uri) || null : null
  const entries = (tracker && store.entriesByTracker[tracker.uri]) || []
  const entry = rkey ? entries.find((e) => e.rkey === rkey) || null : null
  const kind = logKindOf(tracker)
  // A workout's sport (P8.5): its words, and its body; null for anything else.
  const sport = kind === 'form' ? sportOf(tracker) : null
  // A form's private columns that can't be written here, with their reason.
  const locks = usePrivateInputLocks(tracker, kind === 'form' ? entry : null)
  const color = tracker ? colorIdOf(tracker) : 'grey'
  const name = tracker?.value?.name || 'Tracker'
  const refusal = tracker ? refusalFor(tracker) : ''
  const partsState = usePartsState()
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState }
  const privacyId = useId()
  const inputRef = useRef(null)
  const noteRef = useRef(null)
  const stepRef = useRef(null)
  // A workout's moving time, focused when a save is refused because it doesn't read.
  const movingRef = useRef(null)

  // ---- which day
  const today = dayKey(now)
  const [day, setDay] = useState(() => dayChoiceFor(initialDate, now))
  const [picked, setPicked] = useState(() => (initialDate && dayChoiceFor(initialDate, now) === 'pick' ? initialDate : logDateFor('yesterday', null, now)))
  // The date the inputs are for: History's edit keeps its own, whatever the clock does.
  const chosen = edit && initialDate ? initialDate : logDateFor(day, picked, now)
  const [typedFor, setTypedFor] = useState(chosen)
  const date = entry ? entry.value?.date : chosen

  // ---- the inputs (one set of state; each kind reads its own)
  // A measured amount's plan reads in the reader's system (the store keeps the
  // units viewer current before this renders).
  const system = viewerSystem()
  const plan = useMemo(
    () => (tracker && (kind === 'amount' || kind === 'count') ? amountPlan(tracker, entries, date || today, { now, edit }) : null),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [tracker, entries, kind, date, today, now, edit, system],
  )
  // The system and plan the held figures were last seeded or moved in.
  const held = useRef({ system, plan })
  const existingScaled = tracker && date ? valuesByDate(entries)[date] : undefined
  const existingReal = existingScaled == null ? null : fromStored(Number(existingScaled) || 0, tracker?.value?.scale || 0)
  const [amount, setAmount] = useState(0)
  const [rating, setRating] = useState(null)
  const [yes, setYes] = useState(null)
  const [note, setNote] = useState('')
  const [text, setText] = useState('')
  const [title, setTitle] = useState('')
  const [choice, setChoice] = useState('')
  const [draft, setDraft] = useState({})
  // The row a form's draft was filled from (History's entry, or the last
  // session's row): a measured cell left as it read keeps its stored figure.
  const [draftSeed, setDraftSeed] = useState(null)
  const [session, setSession] = useState({ startMin: 0, endMin: 30, category: '', touched: false })
  const [match, setMatch] = useState({ result: '', opponent: '', mine: '', theirs: '' })
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [tried, setTried] = useState(false)
  // Anything typed, picked or changed since the inputs were seeded: a reload
  // (a waiting app update) must not throw it away.
  const [touched, setTouched] = useState(false)
  // A journal (a list) keeps or removes the photos it has and adds new ones,
  // also while editing (hooks/useJournalPhotos); a dataset row takes photos
  // only when it is new. A tracker in a private space takes none: a photo
  // goes to the public repo's blobs and is shown by a public URL.
  const listKind = ['note', 'composer', 'choice'].includes(kind)
  const inSpace = !!spaceOf(tracker)
  const images = useImageDrafts({ noun: kind === 'form' ? `a ${sport?.noun || 'row'}` : 'an entry', disabled: edit || listKind || inSpace })
  const photos = useJournalPhotos({ entry: listKind ? entry : null, disabled: !listKind || inSpace })
  const typed = touched || images.drafts.length > 0 || photos.changed
  useLogSheetBusy({ trackerUri, date: initialDate, rkey, edit }, open && typed)
  const touch = (set) => (...args) => {
    setTouched(true)
    set(...args)
  }

  // Midnight passing under the sheet moves Today and Yesterday on: with
  // something typed the sheet stays on its date, under the choice that names
  // it now; with nothing typed it goes along.
  const keepInputs = useRef('')
  if (typedFor !== chosen) {
    const kept = typed ? keptDay({ day, picked, date: typedFor }, now) : null
    if (kept) {
      setDay(kept.day)
      setPicked(kept.picked)
      if (kept.date !== typedFor) keepInputs.current = `${uri}|${kept.date}|${rkey}`
    }
    setTypedFor(kept ? kept.date : chosen)
  }
  const chooseDay = (set) => (v) => {
    set(v)
    setTypedFor(null)
  }

  // Seed the inputs when the tracker, the day or the entry changes.
  const seedKey = `${uri}|${date}|${rkey}`
  useEffect(() => {
    if (!tracker) return
    const keep = keepInputs.current === seedKey
    keepInputs.current = ''
    if (keep) return
    held.current = { system, plan }
    setError('')
    setTried(false)
    setTouched(false)
    if (plan) setAmount(plan.initial)
    if (kind === 'rating') setRating(existingReal)
    if (kind === 'yesno') setYes(existingReal == null ? null : existingReal >= 1)
    if (NUMBER_KINDS.includes(kind)) {
      const n = entries.find((e) => e.value?.date === date)?.value?.note || ''
      setNote(edit ? n : '')
    }
    if (entry && ['note', 'composer', 'choice'].includes(kind)) {
      setText(entry.value?.note || '')
      setTitle(entry.value?.title || '')
      setChoice(entry.value?.choice || '')
    }
    if (kind === 'form') {
      const defs = tracker.value?.fields || []
      setDraft(entry ? rowToDraft(defs, entry, { tracker }) : blankDraft(defs))
      setDraftSeed(entry || null)
      setNote(entry?.value?.note || '')
    }
    if (kind === 'session') {
      const seed = seedFor(entry, date || today, now)
      setSession({ startMin: seed.startMin, endMin: seed.endMin, category: seed.category || (!entry ? tracker.value?.categories?.[0] || '' : ''), touched: false })
      setNote(seed.note || '')
    }
    // Seed once per tracker, day and entry; later edits to the store don't reset what is typed.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [seedKey, !!tracker])

  // A change of system while open moves the held measured figures into it
  // (amountInSystem, draftInSystem); the note and everything else stay.
  useEffect(() => {
    const was = held.current
    held.current = { system, plan }
    if (!tracker || was.system === system) return
    const from = { system: was.system }
    const to = { system }
    if (kind === 'amount' && isMeasured(tracker)) setAmount((a) => amountInSystem(tracker, a, was.plan, from, to))
    if (kind === 'form') setDraft((d) => draftInSystem(tracker, tracker.value?.fields || [], d, draftSeed, from, to))
    // Only when the system (or the plan read in it) changes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [system, plan])

  // A locked input can't be typed into, so it shows what the row holds: the
  // edited row's value (as the store holds it now), nothing for a new row.
  // A column that unlocks (the parts were read, spaces came back) takes the
  // row's value then, so an edit never saves it blank. A form with no locked
  // column never runs this.
  const heldLocks = useRef(locks)
  const lockSig = lockedKeys(locks).join('\n')
  useEffect(() => {
    const was = lockedKeys(heldLocks.current)
    heldLocks.current = locks
    if (kind !== 'form' || !tracker || (!was.length && !lockSig)) return
    const cols = tracker.value?.fields || []
    setDraft((d) => heldDraft(d, entry ? rowToDraft(cols, entry, { tracker }) : blankDraft(cols), locks, was))
    const opened = was.filter((k) => !locks[k])
    if (entry && opened.length) setDraftSeed((seed) => seedWith(seed, entry, opened))
    // When the locks, or the row they hold, change.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [lockSig, entry])

  // Picking a tracker swaps the picker for its step, and the row that had
  // focus goes with it: focus moves into the step (spec §8), to its input (the
  // number, the rating, a journal's words), else to the dialog, so its new
  // title is read.
  const fromPicker = useRef(false)
  const pick = (u) => {
    fromPicker.current = true
    setUri(u)
  }
  useEffect(() => {
    if (!fromPicker.current || !tracker) return undefined
    fromPicker.current = false
    const raf = requestAnimationFrame(() => {
      const own = refusal ? null : NUMBER_KINDS.includes(kind) ? inputRef.current : listKind ? noteRef.current : null
      const target = own || stepRef.current?.closest('[role="dialog"]')
      target?.focus({ preventScroll: true })
    })
    return () => cancelAnimationFrame(raf)
    // Once, when the picked tracker's step has rendered.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, !!tracker])

  // ---- the write
  const defs = tracker?.value?.fields || []
  // The required check and "anything to save" skip a locked column.
  const openDefs = unlockedDefs(defs, locks)
  const missing = kind === 'form' ? missingRequired(openDefs, draft, { tracker, seed: draftSeed }) : []
  // A workout's moving time that doesn't read refuses the save, with its reason.
  const movingErr = sport ? movingError(openDefs, draft, { tracker }) : ''
  const sessionSecs = spanMinutes(session.startMin, session.endMin) * 60
  let canSave = !!tracker && !refusal && !!date && !busy
  if (kind === 'rating') canSave = canSave && rating != null
  if (kind === 'yesno') canSave = canSave && yes != null
  if (kind === 'amount' || kind === 'count') canSave = canSave && Number.isFinite(Number(amount)) && (plan?.mode === 'add' ? Number(amount) > 0 : Number(amount) >= 0)
  // A journal's Log it stays live without words, and says why when pressed
  // (composerBlocker under the words); more than four photos can't save.
  const blocker = listKind ? composerBlocker(kind, { text, choice }) : ''
  if (listKind) canSave = canSave && photos.total <= JOURNAL_LIMITS.photos
  // A moving time typed so it doesn't read keeps the button live, so pressing it says why.
  if (kind === 'form') canSave = canSave && (draftToFields(openDefs, draft, { tracker, seed: draftSeed }).length > 0 || !!movingErr)
  if (kind === 'match') canSave = canSave && (!!match.result || String(match.mine).trim() !== '')
  if (kind === 'session') canSave = canSave && (timeLocked(!!entry, session.touched) || sessionSecs > 0)

  const label = logLabel(kind, {
    value: amount,
    unit: plan?.unit,
    scale: plan?.scale,
    plan,
    word: kind === 'rating' ? ratingChoices(tracker || { value: {} }).find((o) => o.value === rating)?.label || '' : '',
    yes,
    seconds: sessionSecs,
    edit: edit || !!entry,
    tracker,
  })

  const done = (words) => {
    pushToast(words, 'success', 2500)
    onClose()
  }

  const save = async () => {
    setTried(true)
    if (!canSave) return
    if (kind === 'form' && movingErr) {
      movingRef.current?.focus()
      return
    }
    if (kind === 'form' && missing.length) return
    if (blocker) {
      noteRef.current?.focus()
      return
    }
    setBusy(true)
    setError('')
    try {
      if (NUMBER_KINDS.includes(kind)) {
        let real = Number(amount)
        let p = plan
        if (kind === 'rating') {
          real = rating
          p = { mode: 'set', existing: existingReal }
        } else if (kind === 'yesno') {
          real = yes ? 1 : 0
          p = { mode: 'set', existing: existingReal }
        }
        // In edit mode the Note field was seeded with the day's note, so an emptied field clears it.
        const w = numberWrite(tracker, p, date, real, note, { seededNote: edit })
        const res = w.call === 'editDay' ? await STORE.editDay(tracker, w.date, w.value, w.opts) : await STORE.logNumber(tracker, w.value, w.opts)
        const when = date !== today ? `, ${longDay(date)}` : ''
        if (res?.ok) done(`${numberSavedWords(kind, label, name, { edit, yes })}${when}`)
      } else if (listKind) {
        // New photos go up first (they need a connection); the entry itself rides the outbox.
        const uploaded = await photos.upload()
        const pick = kind === 'choice' ? choice : undefined
        const res = entry
          ? await editListEntry(tracker, entry, { text, title, choice: pick, images: photos.imagesFor(uploaded) })
          : await addListEntry(tracker, { text, title, choice: pick, date, images: uploaded })
        if (res?.ok) {
          photos.clear()
          done(savedWords(name, { edit: !!entry }))
        }
      } else if (kind === 'form') {
        const fields = draftToFields(defs, draft, { tracker, seed: draftSeed })
        if (entry) {
          const res = await editRow(tracker, entry, { fields, note })
          if (res?.ok) done(sport ? `Saved the ${sport.noun}` : 'Saved the row')
        } else {
          const imgs = await images.upload()
          // A new row logs nothing of a locked column: there is nothing held to keep.
          const res = await addRow(tracker, { fields: withoutLocked(fields, locks), date, note, images: imgs })
          if (res?.ok) {
            images.clear()
            done(sport ? `Logged a ${sport.noun}` : `Logged ${name}`)
          }
        }
      } else if (kind === 'session') {
        const times = sessionTimes(date, session.startMin, session.endMin)
        if (entry) {
          const patch = timeLocked(true, session.touched)
            ? { category: session.category, note }
            : { startedAt: times.startedAt, endedAt: times.endedAt, category: session.category, note }
          await editTimeEntry(tracker, entry, patch)
          done('Saved the session')
        } else {
          const res = await addTimeEntry(tracker, { ...times, category: session.category || undefined, note: note || undefined })
          if (res?.ok) done(`Logged ${label.replace(/^Log /, '')} of ${name}`)
        }
      } else if (kind === 'match') {
        const v = tracker.value || {}
        const key = v.scoring?.key
        const scale = (v.roundFields || []).find((f) => f.key === key)?.scale || 0
        const rounds = []
        if (key && String(match.mine).trim() !== '') {
          const round = { fields: [{ key, value: toStored(Number(match.mine) || 0, scale) }] }
          if (String(match.theirs).trim() !== '') round.oppFields = [{ key, value: toStored(Number(match.theirs) || 0, scale) }]
          rounds.push(round)
        }
        const res = await logGameSession(tracker, { rounds, opponent: match.opponent, result: match.result || undefined, date })
        if (res?.ok) done(`Logged a match of ${name}`)
      }
    } catch (e) {
      setError(e?.message || 'That did not save. Try again.')
    } finally {
      setBusy(false)
    }
  }

  // ---- what the sheet shows
  let headTitle = 'Log something'
  let description = 'Pick a tracker.'
  let leading = null
  let body
  let footer
  // The picker before the first load (an empty snapshot) waits. Offline, an
  // empty snapshot this device read the account into (the check-ins record
  // known) is the account as it is; one it never read says the trackers
  // haven't loaded rather than that there are none. A failed first load
  // says so, with Try again.
  const loadedOnce = !!store.settledAt || !!store.loadedAt || store.trackers.length > 0 || checkinsKnown
  const pickerReady = store.status === 'ready' && (loadedOnce || online === false)
  const empty = pickerEmpty(store.trackers, { failed: store.status === 'error', unloaded: store.status === 'ready' && !loadedOnce && online === false })
  // Try again stays, busy, while the account loads again; once the list
  // lands focus goes to its first row (or the dialog, so its title is read),
  // and back to Try again if it fails again (hooks/useLoadRetry).
  const pickRef = useRef(null)
  const again = useLoadRetry('log', open && !uri && empty === 'failed', {
    target: () => pickRef.current?.querySelector('button, a') || pickRef.current?.closest('[role="dialog"]'),
  })
  if (!uri) {
    body = (
      <div ref={pickRef}>
        <Picker trackers={store.trackers} entriesByTracker={store.entriesByTracker} now={now} onPick={pick} ready={pickerReady} empty={empty} online={online !== false} attempt={again.attempt} />
      </div>
    )
    if (empty && (pickerReady || empty === 'failed')) description = ''
    // Nothing to pick: the way on is the archived ones, or a tracker of your own.
    footer = (
      <>
        <Button variant="secondary" onClick={onClose}>
          Cancel
        </Button>
        {empty === 'failed' && online !== false && (
          <Button ref={again.ref} full busy={again.busy} busyLabel="Loading" onClick={again.retry}>
            Try again
          </Button>
        )}
        {empty === 'archived' && (
          <Button full href={TRACKERS_PATH} linkAs={Link} state={{ openArchived: true }} onClick={onClose}>
            See archived trackers
          </Button>
        )}
        {(empty === 'none' || empty === 'itself') && pickerReady && (
          <Button full href={NEW_TRACKER_PATH} linkAs={Link} onClick={onClose} icon={<Icons.plus size={18} />}>
            New tracker
          </Button>
        )}
      </>
    )
  } else if (!tracker) {
    headTitle = 'Log something'
    description = ''
    body = <p className={s.line}>{store.status === 'ready' ? 'This tracker is gone.' : 'Loading the tracker…'}</p>
    footer = (
      <Button variant="secondary" onClick={onClose}>
        Close
      </Button>
    )
  } else {
    const h = sheetHeading(tracker, entries, { now, edit: edit || !!entry, ctx })
    headTitle = h.title
    description = h.description
    leading = <RowIcon color={color} icon={<TrackerGlyph tracker={tracker} size={22} />} />
    if (refusal) {
      body = (
        <div ref={stepRef} className={s.stack}>
          <p className={s.line}>{refusal}</p>
          {kind === 'steps' && (
            <Button variant="secondary" href={trackerPath(tracker.uri)} linkAs={Link} onClick={onClose}>
              {`Open ${name}`}
            </Button>
          )}
        </div>
      )
      footer = tracker.value?.archivedAt ? (
        <>
          <Button variant="secondary" onClick={onClose}>
            Close
          </Button>
          <Button variant="label" color={color} full onClick={() => toggleArchive(tracker)}>
            Unarchive
          </Button>
        </>
      ) : (
        <Button variant="secondary" onClick={onClose}>
          Close
        </Button>
      )
    } else {
      const pv = privacyFor(tracker, kind === 'match' ? 'match' : listKind ? (photos.total ? 'entry and its photos' : 'entry') : 'entry and its note')
      // A journal's words are its own text area (JournalBody), never a second Note field.
      const showNote = kind !== 'match' && !listKind
      // An amount asks how it went; a rating, a yes/no or a count just leaves room.
      const notePlace = kind === 'session' ? 'What was it?' : kind === 'amount' || kind === 'form' ? 'How did it go?' : 'Anything to add?'
      body = (
        <div ref={stepRef} className={s.stack}>
          {entry || edit ? (
            // Editing one entry keeps its day: a different day would be a new entry, not this one.
            <p className={s.line}>{longDay(entry ? entry.value?.date : date)}</p>
          ) : (
            <DayPicker day={day} onDay={chooseDay(setDay)} date={picked} onDate={chooseDay(setPicked)} max={today} dateHint={day === 'pick' && !date ? 'Pick a day up to today.' : undefined} />
          )}
          {kind === 'amount' && plan && <AmountBody tracker={tracker} plan={plan} value={amount} onChange={touch(setAmount)} color={color} inputRef={inputRef} />}
          {kind === 'count' && plan && <CountBody tracker={tracker} plan={plan} value={amount} onChange={touch(setAmount)} color={color} inputRef={inputRef} />}
          {kind === 'rating' && (
            <RatingBody tracker={tracker} value={rating} onChange={touch(setRating)} inputRef={inputRef} hint={existingReal != null && !edit ? `${dayChoiceFor(date, now) === 'today' ? 'Today' : 'That day'} is rated already. Saving changes it.` : ''} />
          )}
          {kind === 'yesno' && (
            <YesNoBody tracker={tracker} value={yes} onChange={touch(setYes)} inputRef={inputRef} hint={existingReal != null && !edit ? `${dayChoiceFor(date, now) === 'today' ? 'Today' : 'That day'} is logged already. Saving changes it.` : ''} />
          )}
          {listKind && (
            <JournalBody
              kind={kind}
              tracker={tracker}
              text={text}
              setText={touch(setText)}
              title={title}
              setTitle={touch(setTitle)}
              choice={choice}
              setChoice={touch(setChoice)}
              photos={photos}
              did={splitAtUri(tracker.uri)?.did}
              describedBy={privacyId}
              inputRef={noteRef}
              error={tried ? blocker : ''}
              photosLocked={inSpace ? SPACE_PHOTOS : ''}
            />
          )}
          {kind === 'form' && sport && (
            <WorkoutBody
              tracker={tracker}
              draft={draft}
              setDraft={touch(setDraft)}
              images={images}
              edit={!!entry}
              missing={tried ? missing : []}
              error={movingErr}
              tried={tried}
              movingRef={movingRef}
              locks={locks}
              onRepeat={
                !entry && lastSession(entries).rows.length
                  ? () => {
                      const row = lastSession(entries).rows[0]
                      setDraftSeed(row)
                      // A locked column stays empty: the new row logs nothing of it.
                      touch(setDraft)(heldDraft(rowToDraft(defs, row, { tracker }), blankDraft(defs), locks))
                    }
                  : null
              }
              repeatLabel={repeatWords(defs, lastSession(entries), today, sport)}
            />
          )}
          {kind === 'form' && !sport && (
            <FormBody
              tracker={tracker}
              draft={draft}
              setDraft={touch(setDraft)}
              images={images}
              edit={!!entry}
              missing={tried ? missing : []}
              locks={locks}
              onRepeat={
                !entry && lastSession(entries).rows.length
                  ? () => {
                      const row = lastSession(entries).rows[0]
                      setDraftSeed(row)
                      // A locked column stays empty: the new row logs nothing of it.
                      touch(setDraft)(heldDraft(rowToDraft(defs, row, { tracker }), blankDraft(defs), locks))
                    }
                  : null
              }
              repeatLabel={repeatWords(defs, lastSession(entries), today)}
            />
          )}
          {kind === 'form' && inSpace && !entry && <p className={s.line}>{SPACE_PHOTOS}</p>}
          {kind === 'session' && <SessionBody tracker={tracker} session={session} setSession={touch(setSession)} />}
          {kind === 'match' && <MatchBody tracker={tracker} match={match} setMatch={touch(setMatch)} />}
          <div>
            {showNote && (
              <Field ref={noteRef} label="Note" placeholder={notePlace} value={note} onChange={(e) => touch(setNote)(e.target.value)} maxLength={3000} aria-describedby={privacyId} />
            )}
            <PrivacyNote id={privacyId} kind={pv.kind} notEncrypted={pv.kind === 'space' ? SPACE_COPY.notEncrypted : undefined} className={s.privacy}>
              {pv.text}
            </PrivacyNote>
          </div>
          {error && (
            <p className={s.error} role="alert">
              <Icons.alert size={16} />
              {error}
            </p>
          )}
        </div>
      )
      footer = (
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="label" color={color} full busy={busy} busyLabel="Saving" disabled={!canSave} onClick={save}>
            {label}
          </Button>
        </>
      )
    }
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={headTitle}
      description={description || undefined}
      leading={leading}
      footer={footer}
      // A journal opens on its words, so you can start writing at once.
      initialFocus={tracker && !refusal && (kind === 'note' || kind === 'composer') ? noteRef : undefined}
    >
      {body}
    </ResponsiveSheet>
  )
}
