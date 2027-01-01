import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { createFolder, privatePartSpace, toggleCheckinTracker, toggleFolderMember, trackerByUri, updateTracker, useTrackers } from '../state/trackerStore.js'
import { ensurePersonalSpace, getSpaceState, useSpaces } from '../state/spaceStore.js'
import { useOnline } from '../state/syncStore.js'
import { pushToast } from '../state/toastStore.js'
import { goalEquals } from '../utils/trackerSettings.js'
import {
  areaSpaceKind,
  checkinsWith,
  draftFromTracker,
  folderChoices,
  lockedDraft,
  keepRowIds,
  locksFor,
  membershipToggles,
  mergeMilestones,
  removedParts,
  sameValue,
  settingsBlocker,
  settingsGoal,
  settingsPatch,
} from '../utils/trackerForm.js'
import { clampText } from '../utils/trackerDraft.js'
import { effectiveEngagement, engagementToSave } from '../utils/engagement.js'
import { ownFieldVisibility, routeOf } from '../utils/fieldPrivacy.js'
import { routesOf } from '../utils/workout.js'
import { areasWith, canJoinArea } from '../utils/areas.js'

const NO_METRICS = Object.freeze([])
const NO_VISIBILITY = new Map()

/** Said when a column is made private offline before the private space exists. */
export const PRIVATE_SPACE_OFFLINE = "You're offline. A private space is made the first time you use one, so try again when you're back."
/** Said when a column is made private where spaces can't be reached. */
export const PRIVATE_SPACE_UNAVAILABLE = 'Private spaces aren’t available here, so no column can be made private.'

/**
 * Before a save that keeps a column's values in your private space for the
 * first time (D-26, P8.3), that space must exist: it is made on demand,
 * over the network (spaceStore.ensurePersonalSpace), never by the store.
 * Resolves true to go on; false after saying why not. `newlyPrivate`:
 * whether the write names a private column it didn't hold as private.
 */
export async function readyPrivateSpace(newlyPrivate, { online = true } = {}) {
  if (!newlyPrivate || getSpaceState().personal) return true
  if (!online) {
    pushToast(PRIVATE_SPACE_OFFLINE, 'error')
    return false
  }
  if (!getSpaceState().supported) {
    pushToast(PRIVATE_SPACE_UNAVAILABLE, 'error')
    return false
  }
  return !!(await ensurePersonalSpace())
}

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
 * `setGoal` / `clearGoal`; its figures at the precision the record is left
 * with, `trackerForm.settingsGoal`), the visibility (`setVisibility`), who can like
 * and reply (a real mode, stamped: `utils/engagement.js#engagementToSave`), the share config (`saveShareConfig`'s
 * rule) and a project's steps (what was changed of each, over the steps
 * stored now, `trackerForm.mergeMilestones`); then each check-in
 * whose membership flipped (`toggleCheckinTracker`). A Save that makes a
 * form's column private (P8.3), or a workout's routes (P8.6), first makes
 * sure your private space exists (`readyPrivateSpace`: made on demand, never
 * offline; nothing is written when it can't be).
 *
 *   form            { draft, setDraft, patch, patchConfig, locks, mode: 'settings', storedKeys,
 *                   storedRollupKeys, storedVisibility, storedFields, privacy, storedRoutes,
 *                   routedCount }: `storedVisibility`
 *                   maps a form's stored columns to their own visibility, `storedFields` are
 *                   its stored columns (a workout's column turned off and on again is its
 *                   stored self, D-28), `privacy` is what a
 *                   column's Who can see it reads ({ visibility: the draft's, inSpace,
 *                   privateOffered: spaces work here }; D-26, P8.3), `storedRoutes` a
 *                   workout's routes as stored ('public', 'private', or null for off)
 *                   and `routedCount` how many of its rows hold one (P8.6)
 *   locks           `trackerForm.locksFor` (what is fixed once you log); an
 *                   entry that arrives while the form is open fixes it here
 *                   too: the draft goes back to the record's own, its goal,
 *                   targets and picks with it (`trackerForm.lockedDraft`)
 *   goal, setGoal, normalizeGoal   the goal editor's value, edits and first read
 *   checkinIds, setCheckinIds
 *   folders         the areas it can be in (D-27; the records are folders:
 *                   trackerForm#folderChoices, never a group's descriptor,
 *                   and for one kept in the personal space only where its
 *                   area's private part can be written); folderIds (the
 *                   areas holding it as joined, so one kept in the personal
 *                   space is found through its area's part), setFolderIds;
 *                   newFolder, setNewFolder (an area made on Save, with it
 *                   inside). Save toggles each changed area through the
 *                   store (toggleFolderMember), which splits the members
 *                   between the folder and its part.
 *   spaceKind       the space it is in for its areas: null, 'personal' or
 *                   'group' (trackerForm#areaSpaceKind)
 *   partWritable    whether one kept in the personal space can join an area
 *                   here (its part can be written: privatePartSpace())
 *   share, setShare
 *   metrics, setMetrics   the tracker's metrics as the draft holds them
 *                   (D-26, P8.2: `draft.metrics`, [] when none). Unlike the
 *                   goal they are part of the settings patch: `buildFields`
 *                   writes them (`trackerMetrics.cleanMetrics`, a blank name
 *                   saved as the name it offered), so Save sends `metrics` in
 *                   `changes.fields` only when they changed, and removing the
 *                   last one sends it undefined. setMetrics takes the next
 *                   list or a function of the current one (utils/metricForm.js
 *                   makes each edit). Never fixed once you log.
 *   blocker         what stops Save, in words ('' when nothing)
 *   removed         { columns, totals, metrics }: stored parts Save would
 *                   remove, and the names of the metrics it would break (a
 *                   column, a total or a category they read is going)
 *   goalKey         changes when a load replaces the goal under the goal
 *                   form (it keeps its own figures), so the form starts over
 *   dirty, saving, save(), reset()
 *   clearConnection()  forget the connection in the draft and its baseline
 *                      (after Disconnect wrote it), keeping other edits
 *   adoptConnection(c, fields) the same for a connection just written
 *                      (Connect); `fields` are what connecting wrote with it
 *                      (input method, unit, precision, goal, and `metrics`
 *                      when it re-wrote their targets out of base units),
 *                      which the draft and its baseline both follow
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
  const { folders: allFolders, folderParts, entriesByTracker } = useTrackers()
  const spaces = useSpaces()
  const online = useOnline()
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
  // A workout's stored columns (D-28): one turned off and on again is its stored self.
  const storedFields = tracker?.substrate === 'dataset' ? tracker.value?.fields || null : null
  const storedRollupKeys = useMemo(() => new Set((tracker?.value?.rollups || []).map((r) => r.key)), [tracker])
  // A form's stored columns' own visibility (P8.3): key → 'public' | 'unlisted' | 'private'.
  const storedVisibility = useMemo(() => {
    if (tracker?.substrate !== 'dataset') return NO_VISIBILITY
    return new Map((tracker.value?.fields || []).filter((f) => f?.key).map((f) => [f.key, ownFieldVisibility(f)]))
  }, [tracker])
  // A workout's routes as stored (P8.6: 'public', 'private' or null, off),
  // and how many of its rows hold one, read over the joined rows (a private
  // route is in its part), so Routes can say where the saved ones stay.
  const storedRoutes = routesOf(tracker)
  const rowsHere = uri ? entriesByTracker?.[uri] : null
  const routedCount = useMemo(() => (storedRoutes && Array.isArray(rowsHere) ? rowsHere.filter((r) => routeOf(r)).length : 0), [storedRoutes, rowsHere])
  const stored = useMemo(() => checkinsWith(checkins, uri), [checkins, uri])
  const checkinIds = ids ?? stored
  // Its areas (D-27): where a part goes is read each render (the space
  // state can change under it), and the areas holding it are read through
  // their parts, so one kept in the personal space shows its areas ticked.
  const partSpace = privatePartSpace()
  const spaceKind = areaSpaceKind(tracker?.space)
  const partWritable = !!tracker && canJoinArea(tracker, { partSpace })
  const folders = useMemo(() => (tracker ? folderChoices(allFolders, { tracker, partSpace }) : []), [allFolders, tracker, partSpace])
  const storedFolders = useMemo(() => {
    const holding = new Set(areasWith(uri, allFolders, folderParts).map((f) => f.uri))
    return folders.filter((f) => holding.has(f.uri)).map((f) => f.uri)
  }, [folders, allFolders, folderParts, uri])
  const folderIds = folderPick ?? storedFolders
  const newFolderName = clampText(String(newFolder || '').trim(), 100, 200).trim()

  const patch = useCallback((p) => setDraft((d) => ({ ...d, ...p })), [])
  const patchConfig = useCallback((p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } })), [])
  const setGoal = useCallback((goal) => setDraft((d) => ({ ...d, goal: goal || null })), [])
  // Metrics ride the settings patch (buildFields writes them), not a setter of their own.
  const setMetrics = useCallback((m) => setDraft((d) => ({ ...d, metrics: typeof m === 'function' ? m(d.metrics || []) : m })), [])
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

  // A column's Who can see it reads the tracker's visibility as edited, its
  // space, and whether A private space can be offered here (spaces work).
  const draftVisibility = draft?.visibility
  const inSpace = !!tracker?.space
  const privateOffered = !!spaces.supported
  const privacy = useMemo(() => ({ visibility: draftVisibility, inSpace, privateOffered }), [draftVisibility, inSpace, privateOffered])
  const form = useMemo(
    () => ({ draft, setDraft, patch, patchConfig, locks, mode: 'settings', storedKeys, storedRollupKeys, storedVisibility, storedFields, privacy, storedRoutes, routedCount }),
    [draft, patch, patchConfig, locks, storedKeys, storedRollupKeys, storedVisibility, storedFields, privacy, storedRoutes, routedCount],
  )

  // What is fixed by now reads as the record has it, before anything is typed over it.
  useEffect(() => {
    if (!tracker || !initial || !draft || openedFor.current !== uri) return
    const held = lockedDraft(initial, draft, tracker, locks, { goalBase })
    if (held !== draft) setDraft(held)
  }, [tracker, uri, initial, draft, locks, goalBase])

  const changes = useMemo(() => {
    if (!tracker || !initial || !draft) return null
    const fields = settingsPatch(initial, draft, tracker, locks)
    const { changed: goalChanged, goal } = settingsGoal(initial, draft, tracker, locks, { goalBase })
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
    return { fields, goalChanged, goal, opened: initial.config?.milestones || null, visChanged, engChanged, shareChanged, stepsChanged, toggles, folderToggles, any }
  }, [tracker, initial, draft, locks, goalBase, share, shareBase, stored, checkinIds, storedFolders, folderIds, newFolderName])

  const clean = !!changes && !changes.any
  useEffect(() => {
    if (!tracker || openedFor.current !== uri || !clean || saving || tracker === loadedFrom.current) return
    // A resync can hand a new object (another mark, another version): with
    // the same stored content it only moves the baseline. A real change reads the form again, its column
    // rows keeping their ids (keepRowIds), so focus stays where it was.
    const was = loadedFrom.current
    if (was && sameValue(was.value, tracker.value) && sameValue(was.space || null, tracker.space || null)) loadedFrom.current = tracker
    else load(tracker)
  }, [tracker, uri, clean, saving, load])

  const blocker = useMemo(() => (draft ? settingsBlocker(draft, { storedKeys, privacy }) : ''), [draft, storedKeys, privacy])
  const removed = useMemo(() => (tracker && draft ? removedParts(tracker, draft) : { columns: [], totals: [], metrics: [] }), [tracker, draft])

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
      if (changes.goalChanged) p.goal = changes.goal || undefined
      if (changes.visChanged) p.visibility = draft.visibility === 'public' ? 'public' : 'unlisted'
      // Always a real mode: viewers can't read your account default, so
      // "inherit" would leave the tracker open to everyone.
      if (changes.engChanged) p.engagement = engagementToSave(draft.engagement)
      if (changes.shareChanged) p.share = share.enabled ? share : { ...share, enabled: false }
      if (changes.stepsChanged) p.milestones = mergeMilestones(cur.value?.milestones, draft.config?.milestones, changes.opened)
      // A column made private (P8.3) needs your private space first, made on demand.
      const wasPrivate = new Set((cur.value?.fields || []).filter((f) => ownFieldVisibility(f) === 'private').map((f) => f.key))
      const newlyPrivate = !cur.space && Array.isArray(p.fields) && p.fields.some((f) => f?.visibility === 'private' && !wasPrivate.has(f.key))
      // So does a workout's routes moved there (P8.6), before any is written.
      const routesNewlyPrivate = !cur.space && p.routes?.visibility === 'private' && routesOf(cur) !== 'private'
      if (!(await readyPrivateSpace(newlyPrivate || routesNewlyPrivate, { online }))) return false
      if (Object.keys(p).length && (await updateTracker(cur, p)) === false) return false
      for (const id of changes.toggles) await toggleCheckinTracker(id, uri)
      for (const f of changes.folderToggles) {
        const folder = folders.find((x) => x.uri === f)
        if (folder) await toggleFolderMember(folder, uri)
      }
      if (newFolderName) await createFolder({ name: newFolderName, members: [uri] })
      const fresh = trackerByUri(uri)
      if (fresh) load(fresh)
      pushToast('Saved')
      return true
    } finally {
      setSaving(false)
    }
  }, [changes, saving, uri, draft, tracker, share, load, blocker, folders, newFolderName, online])

  const reset = useCallback(() => {
    const t = trackerByUri(uri) || tracker
    if (t) load(t)
  }, [uri, tracker, load])

  // Connecting and disconnecting write at once: the form follows them (the
  // tracker logs itself, or is logged by hand from now on) without dropping
  // anything else being edited.
  // Connecting from here can also set how it is counted (`fields`: the
  // input method, unit and precision written with it), which the form
  // follows the same way. One that logs itself measures nothing (its
  // figures are in the source's own units, D-24), and when connecting it
  // re-wrote the goal (a measured one's target, out of the base unit), the
  // goal form starts over on the goal written. Its metrics follow the same
  // way when connecting re-wrote their targets (`fields.metrics`).
  const adoptConnection = useCallback((connection, fields = null) => {
    const c = connection && typeof connection === 'object' && connection.collection ? connection : null
    const goal = fields && 'goal' in fields ? fields.goal || null : undefined
    const metrics = Array.isArray(fields?.metrics) ? fields.metrics : undefined
    const follow = (d) => {
      if (!d) return d
      const next = { ...d, connection: c }
      const config = { ...(d.config || {}) }
      if (c) {
        delete config.dimension
        delete config.unitPick
        delete config.precision
      }
      if (fields) {
        if (fields.inputMethod) next.inputMethod = fields.inputMethod
        if ('unit' in fields) {
          if (fields.unit) config.unit = fields.unit
          else delete config.unit
        }
        if (fields.scale != null) config.scale = fields.scale
      }
      next.config = config
      if (goal !== undefined) next.goal = goal
      if (metrics !== undefined) next.metrics = metrics.filter((m) => m && typeof m === 'object').map((m) => ({ ...m, ...(m.goal ? { goal: { ...m.goal } } : {}) }))
      return next
    }
    setInitial(follow)
    setDraft(follow)
    if (goal !== undefined) {
      setGoalBase(goal)
      pristineGoal.current = goal
      setGoalKey((k) => k + 1)
    }
  }, [])
  const clearConnection = useCallback(() => adoptConnection(null), [adoptConnection])

  return {
    form,
    draft,
    locks,
    goal: draft?.goal || null,
    setGoal,
    normalizeGoal,
    metrics: draft?.metrics || NO_METRICS,
    setMetrics,
    checkinIds,
    setCheckinIds: setIds,
    folders,
    folderIds,
    setFolderIds: setFolderPick,
    newFolder,
    setNewFolder,
    spaceKind,
    partWritable,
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
