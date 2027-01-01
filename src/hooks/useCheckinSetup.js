// useCheckinSetup(id): the form behind /check-ins/:id (plan P3.9; `new` makes
// a check-in). It holds one draft of everything the page edits (the name,
// the trackers in ask order and their questions, the schedule, this
// device's times or window, paused) and writes it on one Save:
//   - the shape goes to the public setup record, or the one in your private
//     space for a private check-in (createCheckin / updateCheckin,
//     offline-first, decisions D-1, D-11, D-50; the space is made first,
//     over the network, when there is none yet);
//   - the clock times and the random window go to this device
//     (setCheckinDevice), never the record; the store takes them on to your
//     private space where they can be kept there;
//   - each question edited here goes to its tracker (setTrackerPrompt).
// The pure parts (the draft, its schedule, validation) are
// utils/checkinSetup.js.
//
//   const st = useCheckinSetup(id)
//   st.status   'loading' | 'unloaded' (the record couldn't be read yet) |
//               'missing' | 'full' (a new one past the 32) | 'ready'
//   st.draft, st.update(patch | (draft) => patch), st.dirty, st.errors,
//   st.formError, st.nameHint, st.save() → { ok, id?, created?, name?,
//   errors? }, st.reset(), st.remove()
//   st.offerPrivate   can it be kept in your private space (or is it already)?
//   st.moveNote       what changing who sees it does, in words ('' for nothing)
//
// While nothing is unsaved the draft follows the stored check-in (an edit on
// another device, the store's load landing); once something is, it holds.
// Discard goes back to the check-in as it is stored now, not as it was when
// the page opened.
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { createCheckin, deleteCheckin, setTrackerPrompt, trackerByUri, updateCheckin, useCheckinConfig, useCheckinsKnown, useTrackers } from '../state/trackerStore.js'
import { ensurePersonalSpace, useSpaces } from '../state/spaceStore.js'
import { deviceSettingsFor, setCheckinDevice, useCheckinDevice } from '../state/checkinDevice.js'
import { useOnline } from '../state/syncStore.js'
import { usePersonalKeeps } from './usePersonalKeeps.js'
import { useReader } from './useReader.js'
import {
  MAX_CHECKINS,
  deviceFromDraft,
  draftFrom,
  draftKey,
  isDirty,
  privateMoveNote,
  promptChanges,
  savedTrackerUris,
  scheduleFromDraft,
  suggestName,
  suggestTime,
  trackerCounts,
  validateDraft,
} from '../utils/checkinSetup.js'

const NO_SPACE = 'Your private space couldn’t be made. Try again in a moment.'
const NO_SPACE_OFFLINE = 'You’re offline, and a private space is made online. Try again when you’re back.'
const NOT_LOADED = 'Your check-ins haven’t loaded yet. Try again in a moment.'
const FULL = `You have ${MAX_CHECKINS} check-ins, the most there can be. Delete one to make another.`

export function useCheckinSetup(id) {
  const isNew = id === 'new'
  const config = useCheckinConfig()
  const known = useCheckinsKnown()
  const knownRef = useRef(known)
  knownRef.current = known // read after an await, when a confirm may have landed
  const checkinsKnownNow = () => knownRef.current
  const { trackers, settledAt, checkinRecords } = useTrackers()
  const { personal } = useSpaces()
  const keeps = usePersonalKeeps('checkins', 'checkin')
  const online = useOnline()
  const deviceSnap = useCheckinDevice()
  const list = useMemo(() => (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string'), [config])
  const checkin = isNew ? null : list.find((c) => c.id === id) || null
  const byUri = useMemo(() => new Map((trackers || []).map((t) => [t.uri, t])), [trackers])

  // `deviceSnap` is the snapshot deviceSettingsFor reads.
  const device = useMemo(() => (checkin ? deviceSettingsFor(checkin.id) : {}), [checkin, deviceSnap]) // eslint-disable-line react-hooks/exhaustive-deps
  const suggest = useMemo(() => suggestTime(list.flatMap((c) => deviceSettingsFor(c.id).times)), [list, deviceSnap]) // eslint-disable-line react-hooks/exhaustive-deps
  const base = useMemo(() => (isNew || checkin ? draftFrom(checkin, device, { suggest }) : null), [isNew, checkin, device, suggest])
  const baseKey = draftKey(base)

  const [form, setForm] = useState(() => ({ initial: base, draft: base }))
  const [showErrors, setShowErrors] = useState(false)
  const [formError, setFormError] = useState('')
  const [saving, setSaving] = useState(false)
  const [created, setCreated] = useState(false) // the page is on its way out

  // Follow the stored check-in while nothing is unsaved.
  useEffect(() => {
    setForm((cur) => {
      if (!base) return cur
      if (!cur.draft || !isDirty(cur.draft, cur.initial, byUri)) return { initial: base, draft: base }
      return cur
    })
    // baseKey says when `base` means something new.
  }, [baseKey, !!base]) // eslint-disable-line react-hooks/exhaustive-deps

  const draft = form.draft
  const dirty = isDirty(draft, form.initial, byUri)
  const counts = useMemo(() => trackerCounts(draft?.trackers, byUri, draft?.private), [draft?.trackers, draft?.private, byUri])
  const hasPast = useMemo(() => !!checkin && (checkinRecords || []).some((r) => r.value?.checkin === checkin.id), [checkin, checkinRecords])
  const moveNote = privateMoveNote(draft, checkin, byUri, hasPast)
  const others = useMemo(() => list.filter((c) => c.id !== checkin?.id).map((c) => c.name), [list, checkin])
  const nameHint = suggestName(others, draft?.kind === 'times' ? draft.times?.[0] : suggest)
  // An error can hold a time ("Add a time, like 8:30 PM.").
  const reader = useReader()
  const errors = useMemo(
    () => (showErrors && draft ? validateDraft(draft, { asked: counts.asked, missing: counts.missing, nameHint }) : {}),
    [showErrors, draft, counts, nameHint, reader],
  )

  const update = useCallback((patch) => {
    setFormError('')
    setForm((cur) => {
      if (!cur.draft) return cur
      const p = typeof patch === 'function' ? patch(cur.draft) : patch
      return p ? { ...cur, draft: { ...cur.draft, ...p } } : cur
    })
  }, [])

  // Discard: the check-in as it is stored now.
  const reset = useCallback(() => {
    setShowErrors(false)
    setFormError('')
    setForm({ initial: base, draft: base })
  }, [base])

  const save = useCallback(async () => {
    const d = draft
    if (!d || saving) return { ok: false }
    const found = validateDraft(d, { asked: counts.asked, missing: counts.missing, nameHint })
    if (Object.keys(found).length) {
      setShowErrors(true)
      return { ok: false, errors: found }
    }
    if (isNew && known && list.length >= MAX_CHECKINS) {
      setFormError(FULL)
      return { ok: false, errors: { form: FULL } }
    }
    setSaving(true)
    setFormError('')
    try {
      // A private one needs your private space, made the first time it is used.
      if (d.private && !checkin?.private && !personal) {
        const space = online === false ? null : await ensurePersonalSpace({ quiet: true })
        if (!space) {
          const why = online === false ? NO_SPACE_OFFLINE : NO_SPACE
          setFormError(why)
          return { ok: false, errors: { form: why } }
        }
      }
      const trackers = savedTrackerUris(d.trackers, d.private)
      const fields = { name: d.name.trim(), trackers, schedule: scheduleFromDraft(d), private: !!d.private }
      const saved = isNew ? await createCheckin(fields) : await updateCheckin(id, { ...fields, paused: !!d.paused })
      if (!saved) {
        // The store refused: the record couldn't be read (the store says so
        // in a toast, so the bar doesn't repeat it), the 32 filled up
        // meanwhile, or this check-in went meanwhile.
        if (!checkinsKnownNow()) return { ok: false, errors: { form: NOT_LOADED } }
        const why = isNew ? FULL : 'This check-in was deleted, on this device or another, so there’s nothing to save it to.'
        setFormError(why)
        return { ok: false, errors: { form: why } }
      }
      const dev = deviceFromDraft(d)
      if (Object.keys(dev).length) setCheckinDevice(saved.id, dev)
      for (const { tracker, prompt } of promptChanges(d, byUri)) {
        // The current object, never a copy (data-map rule 2).
        await setTrackerPrompt(trackerByUri(tracker.uri) || tracker, prompt)
      }
      setShowErrors(false)
      const clean = { ...d, trackers, prompts: {} }
      setForm({ initial: clean, draft: clean })
      if (isNew) setCreated(true)
      return { ok: true, id: saved.id, created: isNew, name: saved.name }
    } finally {
      setSaving(false)
    }
  }, [draft, saving, counts, nameHint, isNew, known, list.length, id, byUri, checkin, personal, online])

  const remove = useCallback(() => (isNew ? Promise.resolve() : deleteCheckin(id)), [isNew, id])

  // A load that came back (or being offline, where none will) without the
  // record is "not loaded", never "missing" or "none yet".
  const settled = !!settledAt || online === false
  let status = 'ready'
  if (isNew) {
    if (!draft) status = 'loading'
    else if (known && list.length >= MAX_CHECKINS && !saving && !created) status = 'full'
  } else if (!checkin || !draft) {
    if (known) status = checkin ? 'loading' : 'missing'
    else status = settled ? 'unloaded' : 'loading'
  }

  return {
    status,
    isNew,
    checkin,
    list,
    known,
    draft,
    update,
    reset,
    dirty,
    errors,
    formError,
    showErrors,
    saving,
    save,
    remove,
    byUri,
    trackers,
    device,
    nameHint,
    counts,
    offerPrivate: keeps || !!checkin?.private,
    moveNote,
  }
}

export default useCheckinSetup
