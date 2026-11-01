import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { createFolder, toggleCheckinTracker, toggleFolderMember, trackerByUri, updateTracker, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { goalEquals } from '../utils/trackerSettings.js'
import {
  checkinsWith,
  draftFromTracker,
  folderChoices,
  keepRowIds,
  locksFor,
  membershipToggles,
  mergeMilestones,
  removedParts,
  sameValue,
  settingsBlocker,
  settingsPatch,
} from '../utils/trackerForm.js'
import { clampText } from '../utils/trackerDraft.js'
import { effectiveEngagement, engagementToSave } from '../utils/engagement.js'

const shareOf = (t) => {
  const sh = t?.value?.share || {}
  return { enabled: !!sh.enabled, every: Number(sh.every) || 1, includeStreak: sh.includeStreak !== false, message: sh.message || '', trigger: sh.trigger || 'cadence' }
}

/**
 * useTrackerSettings(tracker, { entryCount, checkins }) → a tracker's
 * settings as one form with one Save (P4.5).
 *
 * The page edits a draft (`trackerForm.draftFromTracker`) with the same
 * editors New tracker uses, plus the check-ins that ask for it and its
 * auto-share settings. Nothing is written until `save()`, which sends only
 * what changed: one `updateTracker` with the settings patch
 * (`trackerForm.settingsPatch`: locked settings held, the counter step's
 * guardrails kept), the goal (set, or removed when "No goal"; the same as
 * `setGoal` / `clearGoal`), the visibility (`setVisibility`), who can like
 * and reply (a real mode, stamped: `utils/engagement.js#engagementToSave`), the share config (`saveShareConfig`'s
 * rule) and a project's steps (done steps stay done); then each check-in
 * whose membership flipped (`toggleCheckinTracker`).
 *
 *   form            { draft, setDraft, patch, patchConfig, locks, mode: 'settings', storedKeys }
 *   locks           `trackerForm.locksFor` (what is fixed once you log)
 *   goal, setGoal, normalizeGoal   the goal editor's value, edits and first read
 *   checkinIds, setCheckinIds
 *   folders         the folders it can be filed in (same repo, no group
 *                   descriptors); folderIds, setFolderIds; newFolder,
 *                   setNewFolder (a folder made on Save, with it inside)
 *   share, setShare
 *   blocker         what stops Save, in words ('' when nothing)
 *   removed         { columns, totals }: stored parts Save would remove
 *   goalKey         changes when a load replaces the goal under the goal
 *                   form (it keeps its own figures), so the form starts over
 *   dirty, saving, save(), reset()   save() resolves false when nothing was
 *                   written (blocked, or the tracker's own write refused:
 *                   the store's toast says why and the edit stays), else true
 *   clearConnection()  forget the connection in the draft and its baseline
 *                      (after Disconnect wrote it), keeping other edits
 *   adoptConnection(c) the same for a connection just written (Connect)
 */
export function useTrackerSettings(tracker, { entryCount = 0, checkins = [] } = {}) {
  const uri = tracker?.uri || null
  const [initial, setInitial] = useState(() => (tracker ? draftFromTracker(tracker) : null))
  const [draft, setDraft] = useState(initial)
  const [goalBase, setGoalBase] = useState(() => tracker?.value?.goal || null)
  const [shareBase, setShareBase] = useState(() => shareOf(tracker))
  const [share, setShare] = useState(shareBase)
  const [ids, setIds] = useState(null) // null: as stored
  const [folderPick, setFolderPick] = useState(null) // null: as stored
  const [newFolder, setNewFolder] = useState('')
  const [saving, setSaving] = useState(false)
  const { folders: allFolders } = useTrackers()
  const openedFor = useRef(tracker ? uri : null)
  // The stored tracker the form was last loaded from, and the goal form's mount.
  const loadedFrom = useRef(tracker || null)
  const [goalKey, setGoalKey] = useState(0)
  // The stored goal object while the draft still holds it untouched: the
  // goal form's first read of it becomes the baseline (see normalizeGoal).
  const pristineGoal = useRef(tracker?.value?.goal || null)
  const draftRef = useRef(draft)
  draftRef.current = draft

  // Open (or re-open) on the tracker once it is known. A later store write to
  // the same tracker (a write the server refused, then reverted; another
  // device's edit) follows while nothing is unsaved, and leaves an edit alone.
  const load = useCallback((t) => {
    const same = loadedFrom.current?.uri === t.uri
    loadedFrom.current = t
    // The same tracker read again keeps its column rows' ids (trackerForm#keepRowIds).
    const d = same ? keepRowIds(draftRef.current, draftFromTracker(t)) : draftFromTracker(t)
    // The goal form holds its own figures: a different goal starts it over.
    if (!goalEquals(draftRef.current?.goal || null, d.goal || null)) setGoalKey((k) => k + 1)
    setInitial(d)
    setDraft(d)
    setGoalBase(t.value?.goal || null)
    pristineGoal.current = t.value?.goal || null
    const sh = shareOf(t)
    setShareBase(sh)
    setShare(sh)
    setIds(null)
    setFolderPick(null)
    setNewFolder('')
  }, [])
  useEffect(() => {
    if (tracker && openedFor.current !== uri) {
      openedFor.current = uri
      load(tracker)
    }
  }, [tracker, uri, load])

  const locks = useMemo(() => locksFor(tracker, entryCount), [tracker, entryCount])
  const storedKeys = useMemo(() => new Set(((tracker?.value?.fields || tracker?.value?.roundFields) || []).map((f) => f.key)), [tracker])
  const storedRollupKeys = useMemo(() => new Set((tracker?.value?.rollups || []).map((r) => r.key)), [tracker])
  const stored = useMemo(() => checkinsWith(checkins, uri), [checkins, uri])
  const checkinIds = ids ?? stored
  const folders = useMemo(() => (tracker ? folderChoices(allFolders, { tracker }) : []), [allFolders, tracker])
  const storedFolders = useMemo(() => folders.filter((f) => (f.value?.members || []).includes(uri)).map((f) => f.uri), [folders, uri])
  const folderIds = folderPick ?? storedFolders
  const newFolderName = clampText(String(newFolder || '').trim(), 100, 200).trim()

  const patch = useCallback((p) => setDraft((d) => ({ ...d, ...p })), [])
  const patchConfig = useCallback((p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } })), [])
  const setGoal = useCallback((goal) => setDraft((d) => ({ ...d, goal: goal || null })), [])
  // The goal form reads a goal back in its own words as it mounts (a default
  // scope, an explicit direction). For the stored goal, untouched, that read
  // is the baseline, not an edit; after a change of kind it is an edit.
  const normalizeGoal = useCallback((goal) => {
    const d = draftRef.current
    if (d?.goal && d.goal === pristineGoal.current) {
      pristineGoal.current = goal || null
      setGoalBase(goal || null)
    }
    setDraft((cur) => ({ ...cur, goal: goal || null }))
  }, [])

  const form = useMemo(
    () => ({ draft, setDraft, patch, patchConfig, locks, mode: 'settings', storedKeys, storedRollupKeys }),
    [draft, patch, patchConfig, locks, storedKeys, storedRollupKeys],
  )

  const changes = useMemo(() => {
    if (!tracker || !initial || !draft) return null
    const fields = settingsPatch(initial, draft, tracker, locks)
    const goalChanged = !goalEquals(goalBase, draft.goal)
    const visChanged = !tracker.space && (draft.visibility || 'unlisted') !== (initial.visibility || 'unlisted')
    // Compared as its viewers read it (no mode of its own is everyone), so
    // choosing Everyone on such a tracker is no change.
    const engChanged = effectiveEngagement({ engagement: draft.engagement }) !== effectiveEngagement({ engagement: initial.engagement })
    const shareChanged = !sameValue(share, shareBase)
    const stepsChanged = tracker.substrate === 'project' && !sameValue(initial.config?.milestones, draft.config?.milestones)
    const toggles = membershipToggles(stored, checkinIds)
    const folderToggles = membershipToggles(storedFolders, folderIds)
    const any =
      Object.keys(fields).length > 0 || goalChanged || visChanged || engChanged || shareChanged || stepsChanged || toggles.length > 0 || folderToggles.length > 0 || !!newFolderName
    return { fields, goalChanged, visChanged, engChanged, shareChanged, stepsChanged, toggles, folderToggles, any }
  }, [tracker, initial, draft, locks, goalBase, share, shareBase, stored, checkinIds, storedFolders, folderIds, newFolderName])

  const clean = !!changes && !changes.any
  useEffect(() => {
    if (!tracker || openedFor.current !== uri || !clean || saving || tracker === loadedFrom.current) return
    // Every resync hands a new object: with the same stored content it only
    // moves the baseline. A real change reads the form again, its column
    // rows keeping their ids (keepRowIds), so focus stays where it was.
    const was = loadedFrom.current
    if (was && sameValue(was.value, tracker.value) && sameValue(was.space || null, tracker.space || null)) loadedFrom.current = tracker
    else load(tracker)
  }, [tracker, uri, clean, saving, load])

  const blocker = useMemo(() => (draft ? settingsBlocker(draft, { storedKeys }) : ''), [draft, storedKeys])
  const removed = useMemo(() => (tracker && draft ? removedParts(tracker, draft) : { columns: [], totals: [] }), [tracker, draft])

  const save = useCallback(async () => {
    if (!changes?.any || saving || !uri) return false
    if (blocker) {
      pushToast(`${blocker}.`)
      return false
    }
    setSaving(true)
    try {
      const cur = trackerByUri(uri) || tracker
      const p = { ...changes.fields }
      if (changes.goalChanged) p.goal = draft.goal?.type ? draft.goal : undefined
      if (changes.visChanged) p.visibility = draft.visibility === 'public' ? 'public' : 'unlisted'
      // Always a real mode: viewers can't read your account default, so
      // "inherit" would leave the tracker open to everyone.
      if (changes.engChanged) p.engagement = engagementToSave(draft.engagement)
      if (changes.shareChanged) p.share = share.enabled ? share : { ...share, enabled: false }
      if (changes.stepsChanged) p.milestones = mergeMilestones(cur.value?.milestones, draft.config?.milestones)
      if (Object.keys(p).length) {
        const res = await updateTracker(cur, p)
        // Refused (its group closed to you, …): the store said why in its
        // own toast, nothing was written, and the edit stays in the form.
        if (res?.ok === false) return false
      }
      // The rest are separate writes; one refused (a check-in that can't
      // ask for it, a folder that can't take it) isn't a whole save.
      let partly = false
      for (const id of changes.toggles) if ((await toggleCheckinTracker(id, uri)) == null) partly = true
      for (const f of changes.folderToggles) {
        const folder = folders.find((x) => x.uri === f)
        if (folder && (await toggleFolderMember(folder, uri))?.ok === false) partly = true
      }
      if (newFolderName && !(await createFolder({ name: newFolderName, members: [uri] }))) partly = true
      const fresh = trackerByUri(uri)
      if (fresh) load(fresh)
      // The form now reads what is stored, so what didn't go through shows as it was.
      // Nothing is left unsaved in it either way, so a Save on the way out still leaves.
      pushToast(partly ? 'Saved, but some changes didn’t go through.' : 'Saved', partly ? 'error' : undefined)
      return true
    } finally {
      setSaving(false)
    }
  }, [changes, saving, uri, draft, tracker, share, load, blocker, folders, newFolderName])

  const reset = useCallback(() => {
    const t = trackerByUri(uri) || tracker
    if (t) load(t)
  }, [uri, tracker, load])

  // Connecting and disconnecting write at once: the form follows them (the
  // tracker logs itself, or is logged by hand from now on) without dropping
  // anything else being edited.
  // Connecting from here can also set how it is counted (`fields`: the
  // input method, unit and precision written with it), which the form
  // follows the same way.
  const adoptConnection = useCallback((connection, fields = null) => {
    const c = connection && typeof connection === 'object' && connection.collection ? connection : null
    const follow = (d) => {
      if (!d) return d
      const next = { ...d, connection: c }
      if (fields) {
        if (fields.inputMethod) next.inputMethod = fields.inputMethod
        const config = { ...(d.config || {}) }
        if ('unit' in fields) {
          if (fields.unit) config.unit = fields.unit
          else delete config.unit
        }
        if (fields.scale != null) config.scale = fields.scale
        next.config = config
      }
      return next
    }
    setInitial(follow)
    setDraft(follow)
  }, [])
  const clearConnection = useCallback(() => adoptConnection(null), [adoptConnection])

  return {
    form,
    draft,
    locks,
    goal: draft?.goal || null,
    setGoal,
    normalizeGoal,
    checkinIds,
    setCheckinIds: setIds,
    folders,
    folderIds,
    setFolderIds: setFolderPick,
    newFolder,
    setNewFolder,
    share,
    setShare,
    blocker,
    removed,
    goalKey,
    dirty: !!changes?.any,
    changes,
    saving,
    save,
    reset,
    clearConnection,
    adoptConnection,
  }
}

export default useTrackerSettings
