import { useCallback, useMemo, useRef, useState } from 'react'
import { createFolder, privatePartSpace, useDefaultVisibility, toggleCheckinTracker, toggleFolderMember, useCheckinConfig, useTrackers } from '../state/trackerStore.js'
import { ensurePersonalSpace, useSpaces } from '../state/spaceStore.js'
import { useOnline } from '../state/syncStore.js'
import { pushToast } from '../state/toastStore.js'
import { useCheckinDevice } from '../state/checkinDevice.js'
import { useSettled } from './useSettled.js'
import { useSpaceName } from './useSpaceKind.js'
import { useTrackerDraft } from './useTrackerDraft.js'
import { readyPrivateSpace } from './useTrackerSettings.js'
import { createBlocker, folderChoices, kindOf, logsItself, privateColumns } from '../utils/trackerForm.js'
import { libraryOf } from '../utils/library.js'
import { canJoinArea } from '../utils/areas.js'
import { NAMELESS_CIRCLE } from '../utils/groupKind.js'
import { buildSpaceUri } from '../utils/spaceUri.js'
import { PERSONAL_SKEY, SPACE_TYPES } from '../constants/spaces.js'
import { useAuth } from './useAuth.js'
import { clampText, withDefaultGoal } from '../utils/trackerDraft.js'
import { checkinsOpenTo } from '../utils/checkinSetup.js'
import { PICK_WHO, isHealthDraft } from '../utils/healthData.js'
import { pickMark, wearMark } from '../utils/trackerMark.js'

// How long a name stands still before its emoji and colour follow it.
const MARK_AFTER = 350

/**
 * useCreateTracker() → New tracker's whole state: the draft (useTrackerDraft),
 * plus what step 4 decides (which check-ins ask for it, who can see it, and
 * which space), and the one `create()` that writes it all.
 *
 *   draft       the draft wearing its emoji and colour: the owner's own
 *               picks, else what its name asks for, a moment after the typing
 *               stops (D-77, utils/trackerMark.js). setDraft's updaters are
 *               given the draft without them, so what was worked out is never
 *               written back as if it had been picked
 *   form        { draft, setDraft, patch, patchConfig, pickMark, locks: null, mode: 'create',
 *               privacy } for the shared editors (screens/tracker/settings/*);
 *               `pickMark({ icon?, color? })` is the owner's own pick;
 *               `privacy` is what a form column's Who can see it reads
 *               ({ visibility, inSpace, privateOffered: spaces work here }, P8.3)
 *   blocker     what stops Create, in words ('' when nothing)
 *   checkins, device, checkinIds, setCheckinIds
 *               (the ones that can ask about it: only private ones for one
 *               in your private space, D-50)
 *   checkinsBlocked  why no check-in can ask about it ('' when one can): a
 *               tracker in a group's space, a private one with no private
 *               check-in yet, or one that logs itself from another app (a
 *               check-in skips those)
 *   visibility  'public' | 'unlisted' | 'space': the choice, else the account
 *               default; null for a health tracker nobody has picked for
 *               yet, which stops Create (D-35); setVisibility(v)
 *   isHealth    is it a health one, as named now (utils/healthData.js)?
 *   drawnAs     what a form column's choice was drawn against before that
 *   defaultVisibility, defaultEngagement, spaces ([{ value, label }] when
 *               Spaces work, else null), spaceUri, setSpaceUri, online
 *   folders     the areas it can be in (D-27; the records are folders):
 *               none for one headed for a group's space, and for one headed
 *               for your private space only where an area's private part
 *               can be written (trackerForm#folderChoices); folderIds,
 *               setFolderIds; newFolder, setNewFolder
 *   spaceKind   where it is headed, for its areas: null (public), 'personal'
 *               (A private space, Just you) or 'group'
 *   partWritable  for one headed for your private space, whether an area's
 *               private part can be written here (privatePartSpace(), or
 *               the personal space Create will make, online where spaces work)
 *   seedGoal()  give a yes or no its habit goal once, as the goal step opens
 *   create()    a space destination first (the personal space is made on
 *               demand, NET; also for a form outside a space with a column
 *               kept in A private space, P8.3), then useTrackerDraft.submit (buildFields →
 *               createTracker, connection refresh or import; offline, the
 *               import waits for its settings), then the areas that hold it
 *               (a public one, or one made in your private space where an
 *               area's part can be written; never one in a group's space)
 *               and the check-ins (never for a space tracker, never a
 *               check-in for one that logs itself). Resolves to
 *               `{ tracker, deferredImport }`, or null (the store or this
 *               hook toasts why).
 */
export function useCreateTracker(initial) {
  const td = useTrackerDraft(initial)
  const { draft: bare, setDraft, patch, patchConfig, submit, submitting } = td
  // What the name asks for is worn once the typing pauses, so nothing flickers
  // under it; a name that came with an idea is worn at once.
  const named = useSettled(bare.name, MARK_AFTER, { now: !bare.name || bare.name === bare.markName })
  const draft = useMemo(() => wearMark(bare, named), [bare, named])
  const pick = useCallback((mark) => setDraft((d) => pickMark(d, mark)), [setDraft])
  const { settings, folders: allFolders } = useTrackers()
  const config = useCheckinConfig()
  const device = useCheckinDevice()
  const sp = useSpaces()
  const nameOf = useSpaceName()
  const online = useOnline()
  const { session } = useAuth()
  const [chosenIds, setCheckinIds] = useState([])
  const [choice, setChoice] = useState(null)
  const [spaceUri, setSpaceUri] = useState('')
  const [folderIds, setFolderIds] = useState([])
  const [newFolder, setNewFolder] = useState('')
  const [busy, setBusy] = useState(false)
  const seededFor = useRef(null)

  const defaultVisibility = useDefaultVisibility()
  // A health tracker starts on nothing: who can see it is picked (D-35).
  const isHealth = isHealthDraft(draft)
  // Books, Films and Coffee (D-31, D-82) are never in a space: the records they keep are
  // their app's, public, and a space tracker could never name them.
  const library = !!libraryOf(draft)
  const spaces = useMemo(() => {
    if (!sp.supported || library) return null
    return [
      { value: '', label: 'Just you' },
      ...(sp.groups || []).map((g) => ({ value: g.uri, label: nameOf(g.uri) || NAMELESS_CIRCLE })),
    ]
  }, [sp.supported, sp.groups, nameOf, library])
  const picked = choice === 'space' && !spaces ? null : choice
  const visibility = picked || (isHealth ? null : defaultVisibility)
  const drawnAs = isHealth ? 'public' : defaultVisibility
  const inSpace = visibility === 'space'
  const defaultEngagement = settings?.value?.defaultEngagement || 'everyone'
  const auto = logsItself(kindOf(draft))
  // Its areas (D-27): one headed for your private space (Just you) can be
  // in an area where the area's private part can be written; one headed
  // for a group's space never can. A private space not made yet is made by
  // Create (where spaces work, online), so its areas are offered as for the
  // space it will be: the account's one personal space (PERSONAL_SKEY).
  const spaceKind = inSpace ? (spaceUri && spaceUri !== sp.personal ? 'group' : 'personal') : null
  const { list: checkins, why: noCheckin } = useMemo(() => checkinsOpenTo(spaceKind, config?.value?.checkins), [spaceKind, config])
  const checkinIds = useMemo(() => chosenIds.filter((id) => checkins.some((c) => c.id === id)), [chosenIds, checkins])
  const checkinsBlocked = auto ? 'It logs itself from another app, so a check-in has nothing to ask.' : noCheckin
  const madeAtCreate = spaceKind === 'personal' && !!sp.supported && !sp.personal && online && session?.did
  const partSpace = privatePartSpace() || (madeAtCreate ? buildSpaceUri(session.did, SPACE_TYPES.personal, PERSONAL_SKEY) : null)
  const partWritable = spaceKind === 'personal' && !!partSpace
  const folders = useMemo(() => folderChoices(allFolders, { inSpace: spaceKind || false, partSpace }), [allFolders, spaceKind, partSpace])

  // A yes or no starts on its habit goal (a daily streak, or a limit of 0 to
  // stop), once per kind: choosing "No goal" afterwards sticks.
  const draftRef = useRef(draft)
  draftRef.current = draft
  const seedGoal = useCallback(() => {
    if (kindOf(draftRef.current) !== 'yesno' || seededFor.current) return
    seededFor.current = true
    setDraft((d) => withDefaultGoal(d))
  }, [setDraft])

  // A form column's Who can see it (P8.3) reads the choice above, whether it
  // goes to a space, and whether A private space can be offered here. `open`:
  // it isn't picked yet, so a heart rate column is asked as for a Public one
  // (trackerForm.columnPrivacy).
  const privateOffered = !!sp.supported
  const privacy = useMemo(() => ({ visibility: visibility || drawnAs, inSpace, privateOffered, open: !picked }), [visibility, drawnAs, inSpace, privateOffered, picked])
  const blocker = createBlocker(draft, { privacy }) || (visibility ? '' : PICK_WHO)
  const form = useMemo(
    () => ({ draft, setDraft, patch, patchConfig, pickMark: pick, locks: null, mode: 'create', storedKeys: new Set(), storedRollupKeys: new Set(), online, privacy }),
    [draft, setDraft, patch, patchConfig, pick, online, privacy],
  )

  const create = useCallback(async () => {
    if (busy || submitting) return null
    if (blocker) {
      pushToast(blocker)
      return null
    }
    setBusy(true)
    try {
      let space = null
      if (inSpace) {
        space = spaceUri || sp.personal || null
        if (!space) {
          if (!online) {
            pushToast("You're offline. A private space is made the first time you use one, so try again when you're back.", 'error')
            return null
          }
          space = await ensurePersonalSpace()
          if (!space) return null
        }
      } else if (privateColumns(draft).length && !sp.personal) {
        // A private column's values go to your private space (P8.3): made
        // on demand, as for a tracker in one, before anything is written.
        if (!(await readyPrivateSpace(true, { online }))) return null
      }
      // An untouched choice leaves visibility to the account default (D-6).
      // Offline, the history import can't run: it waits for its settings.
      const deferredImport = !!draft.connectionBackfill && !!draft.connection && !online
      // Made with the mark its whole name asks for, however soon Create was pressed.
      const d = { ...wearMark(bare), visibility: picked === 'public' || picked === 'unlisted' ? picked : undefined, space, connectionBackfill: deferredImport ? false : draft.connectionBackfill }
      const t = await submit(d)
      if (!t) return null
      // Its areas: a public one, or one made in your private space where an
      // area's part can be written (the store keeps it in the part, never
      // in the public folder); never one in a group's space.
      if (canJoinArea(t, { partSpace: privatePartSpace() })) {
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
      if (!t.value?.connection && checkinIds.length) {
        const ids = [...checkinIds]
        ;(async () => {
          for (const id of ids) await toggleCheckinTracker(id, t.uri)
        })()
      }
      return { tracker: t, deferredImport }
    } finally {
      setBusy(false)
    }
  }, [busy, submitting, bare, draft, blocker, inSpace, spaceUri, sp.personal, online, picked, submit, checkinIds, folderIds, folders, newFolder])

  return {
    ...td,
    draft,
    form,
    blocker,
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
    spaceKind,
    partWritable,
    seedGoal,
    visibility,
    isHealth,
    drawnAs,
    setVisibility: setChoice,
    defaultVisibility,
    defaultEngagement,
    spaces,
    spaceUri,
    setSpaceUri,
    inSpace,
    online,
    creating: busy || submitting,
    create,
  }
}

export default useCreateTracker
