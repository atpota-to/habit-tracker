import { useCallback, useMemo, useRef, useState } from 'react'
import { createFolder, toggleCheckinTracker, toggleFolderMember, useCheckinConfig, useTrackers } from '../state/trackerStore.js'
import { ensurePersonalSpace, useSpaces, writableGroups } from '../state/spaceStore.js'
import { useSync } from '../state/syncStore.js'
import { pushToast } from '../state/toastStore.js'
import { useCheckinDevice } from '../state/checkinDevice.js'
import { useTrackerDraft } from './useTrackerDraft.js'
import { createBlocker, folderChoices, kindOf } from '../utils/trackerForm.js'
import { spaceCheckinsWords } from '../utils/checkinSetup.js'
import { spacePlace } from '../utils/groups.js'
import { clampText, withDefaultGoal } from '../utils/trackerDraft.js'

/**
 * useCreateTracker() → New tracker's whole state: the draft (useTrackerDraft),
 * plus what step 4 decides (which check-ins ask for it, who can see it, and
 * which space), and the one `create()` that writes it all.
 *
 *   form        { draft, setDraft, patch, patchConfig, locks: null, mode: 'create' }
 *               for the shared editors (screens/tracker/settings/*)
 *   blocker     what stops Create, in words ('' when nothing)
 *   checkins, device, checkinIds, setCheckinIds
 *   checkinsBlocked  why no check-in can ask about it ('' when one can): a
 *               tracker in a space (check-ins are public records), in words
 *               true of each place, as the who step's other two lines say
 *               it (they aren't told which is picked), or one that logs
 *               itself from another app (a check-in skips those)
 *   visibility  'public' | 'unlisted' | 'space': the choice, else the account
 *               default (D-6); setVisibility(v)
 *   defaultVisibility, defaultEngagement, spaces ([{ value, label, kind,
 *               open }] when Spaces work, else null: "Just you" (kind
 *               'personal'), then every group you can put data in
 *               (spaceStore#writableGroups: kind 'own' or 'hosted', for the
 *               privacy note's lead), spaceUri, setSpaceUri, spaceKind (the
 *               picked one's kind), place (where it goes, in a sentence's
 *               words: utils/groups.js#spacePlace, '' outside a space, for
 *               the who step's lines once they all take it), online
 *   folders     the folders it can be filed in (none for a space tracker);
 *               folderIds, setFolderIds; newFolder, setNewFolder
 *   seedGoal()  give a yes or no its habit goal once, as the goal step opens
 *   create()    a space destination first (the personal space is made on
 *               demand, NET), then useTrackerDraft.submit (buildFields →
 *               createTracker, connection refresh or import; offline, the
 *               import waits for its settings), then the folders and the
 *               check-ins that hold it (never for a space tracker, never
 *               a check-in for one that logs itself). Resolves to
 *               `{ tracker, deferredImport }`, or null (the store or this
 *               hook toasts why).
 */
export function useCreateTracker(initial) {
  const td = useTrackerDraft(initial)
  const { draft, setDraft, patch, patchConfig, submit, submitting } = td
  const { preferences, folders: allFolders } = useTrackers()
  const config = useCheckinConfig()
  const device = useCheckinDevice()
  const sp = useSpaces()
  const { online } = useSync()
  const checkins = useMemo(() => (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string'), [config])
  const [checkinIds, setCheckinIds] = useState([])
  const [choice, setChoice] = useState(null)
  const [spaceUri, setSpaceUri] = useState('')
  const [folderIds, setFolderIds] = useState([])
  const [newFolder, setNewFolder] = useState('')
  const [busy, setBusy] = useState(false)
  const seededFor = useRef(null)

  const defaultVisibility = preferences?.value?.defaultVisibility === 'public' ? 'public' : 'unlisted'
  const spaces = useMemo(() => {
    if (!sp.supported) return null
    return [
      { value: '', label: 'Just you', kind: 'personal', open: false },
      ...writableGroups(sp).map((g) => ({ value: g.uri, label: sp.labelsBySpace?.[g.uri] || g.name || 'A group', kind: g.kind, open: !!g.open })),
    ]
  }, [sp])
  // A group picked earlier that's no longer one you can put data in reads as unpicked.
  const pickedSpace = spaceUri && (spaces || []).some((o) => o.value === spaceUri) ? spaceUri : ''
  const spaceKind = (spaces || []).find((o) => o.value === pickedSpace)?.kind || 'personal'
  const visibility = choice === 'space' && !spaces ? defaultVisibility : choice || defaultVisibility
  const inSpace = visibility === 'space'
  // Where it goes, in a sentence's words: your own space ("Just you", made on
  // create if it isn't yet) or the group picked, never a group called a space.
  const place = inSpace ? spacePlace(spaceKind) : ''
  const defaultEngagement = preferences?.value?.defaultEngagement || 'everyone'
  const auto = kindOf(draft) === 'auto'
  const checkinsBlocked = inSpace
    ? spaceCheckinsWords()
    : auto
      ? 'It logs itself from another app, so a check-in has nothing to ask.'
      : ''
  const folders = useMemo(() => folderChoices(allFolders, { inSpace }), [allFolders, inSpace])

  // A yes or no starts on its habit goal (a daily streak, or a limit of 0 to
  // stop), once per kind: choosing "No goal" afterwards sticks.
  const draftRef = useRef(draft)
  draftRef.current = draft
  const seedGoal = useCallback(() => {
    if (kindOf(draftRef.current) !== 'yesno' || seededFor.current) return
    seededFor.current = true
    setDraft((d) => withDefaultGoal(d))
  }, [setDraft])

  const form = useMemo(
    () => ({ draft, setDraft, patch, patchConfig, locks: null, mode: 'create', storedKeys: new Set(), storedRollupKeys: new Set(), online }),
    [draft, setDraft, patch, patchConfig, online],
  )

  const create = useCallback(async () => {
    if (busy || submitting) return null
    const blocker = createBlocker(draft)
    if (blocker) {
      pushToast(blocker)
      return null
    }
    setBusy(true)
    try {
      let space = null
      if (inSpace) {
        space = pickedSpace || sp.personal || null
        if (!space) {
          if (!online) {
            pushToast("You're offline. A private space is made the first time you use one, so try again when you're back.", 'error')
            return null
          }
          space = await ensurePersonalSpace()
          if (!space) return null
        }
      }
      // An untouched choice leaves visibility to the account default (D-6).
      // Offline, the history import can't run: it waits for its settings.
      const deferredImport = !!draft.connectionBackfill && !!draft.connection && !online
      const d = { ...draft, visibility: choice === 'public' || choice === 'unlisted' ? choice : undefined, space, connectionBackfill: deferredImport ? false : draft.connectionBackfill }
      const t = await submit(d)
      if (!t) return null
      // Folders (same repo only: a public folder must never list a space tracker).
      if (!space) {
        for (const uri of folderIds) {
          const f = folders.find((x) => x.uri === uri)
          if (f) toggleFolderMember(f, t.uri)
        }
        const name = clampText(String(newFolder || '').trim(), 100, 200).trim()
        if (name) createFolder({ name, members: [t.uri] })
      }
      // The check-ins that ask for it, one write each after the tracker; the
      // flow moves on without waiting (the setup record may still be loading).
      // A check-in never asks about a tracker that logs itself, so none is written.
      if (!space && !t.value?.connection && checkinIds.length) {
        const ids = [...checkinIds]
        ;(async () => {
          for (const id of ids) await toggleCheckinTracker(id, t.uri)
        })()
      }
      return { tracker: t, deferredImport }
    } finally {
      setBusy(false)
    }
  }, [busy, submitting, draft, inSpace, pickedSpace, sp.personal, online, choice, submit, checkinIds, folderIds, folders, newFolder])

  return {
    ...td,
    form,
    blocker: createBlocker(draft),
    checkins,
    device,
    checkinIds,
    setCheckinIds,
    checkinsBlocked,
    folders,
    folderIds,
    setFolderIds,
    newFolder,
    setNewFolder,
    seedGoal,
    visibility,
    setVisibility: setChoice,
    defaultVisibility,
    defaultEngagement,
    spaces,
    spaceUri: pickedSpace,
    setSpaceUri,
    spaceKind,
    place,
    inSpace,
    online,
    creating: busy || submitting,
    create,
  }
}

export default useCreateTracker
