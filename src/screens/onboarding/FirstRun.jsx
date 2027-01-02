// First run (plan P6.2; artboards D0a, D0b; data-map §6.13). The root's gate
// shows it, in FocusLayout, while utils/onboarding.js#needsOnboarding holds
// or a replay is open (state/onboardingStore.js); it is not a route. It
// latches itself open on mount (openOnboarding), so the gate cannot swap it
// out from under the person while it seeds trackers.
//
// Steps, in this screen's state (Back and the count move between them):
//   0 invited only for someone who came by an invite (D-78): whether the
//             person who sent it is who invited them (InvitedStep). First,
//             while they remember, and asked nowhere else once it was
//   1 ideas   D0a: what to keep track of (IdeasStep), with what the
//             account's other apps suggest (D-45: hooks/useAppSuggestions.js)
//   2 you     how friends see you, and a pending invite (ProfileStep); left
//             out on a replay that already has a profile and no invite
//   3 setup   D0b: when to check in, and who sees each one (SetupStep)
// Everything the steps ask lives here (the picks, the typed idea, the times,
// the visibility, the profile draft; the invite's answer is kept for the
// session by hooks/useReferralInvite), so Back and Next never lose or re-ask
// anything.
//
// Finish ("First check-in" or "Not now"; "Done" with no check-in) writes, in
// order: the profile (commitOnboardingProfile with utils/firstRunProfile.js
// #profileWrite: nothing for "Use Bluesky", only what was typed for "Start
// fresh"), whether your Bluesky follows and blocks count here (setBskyGraph,
// D-36: only what the profile step showed), the trackers (seedOnboarding, with
// the question and the visibility chosen, through the New tracker producer:
// utils/firstRun.js#seedItemsFor; one suggested from another app starts with
// some of its past, the item's `past`, brought in behind the scenes; one
// chosen for A private space is made in the account's personal space, which
// Finish makes first, over the network, before anything else is written, as
// New tracker does: offline with no space yet, or when it can't be made,
// Finish stops there and says so, and nothing chosen private is ever made
// in the public repo; the check-in it joins is private with it where that
// can be kept, D-50, else no check-in asks about it), the areas (D-27: one per area template
// that two of the picks come from, utils/areas.js#firstRunAreas, written
// through utils/firstRun.js#areaWrites by createArea, quietly, or the area of
// that name extended on a replay by setAreaMembers; SetupStep says so in one
// line), then the Morning and Evening `times` check-ins with their trackers
// (createCheckin, or the existing one extended on a replay; a new one is
// Public, or kept in the private space where the step's menu for it said so
// or a private pick joins it: utils/firstRun.js#planCheckins' `who`, the
// space made first for it too) and this device's
// times (only for a new check-in, or a `times` one whose time was changed:
// utils/firstRun.js#deviceTimesWrite, re-sending a reminder the device has
// on), then completeOnboarding, and opens the check-in or Home. A first run
// that opened on a shared link (OAuth returns to it: SignIn, Landing) ends on
// that link instead of Home, and "First check-in" opens the check-in over it,
// so leaving the check-in lands there. A replay ends on Home, as it always
// has. A replay starts the boxes from the check-ins the account has
// (utils/firstRun.js#startTimes).
//
// Skip, on every step (Esc on desktop, where Skip shows the key), only
// completes onboarding. With nothing picked or typed it is immediate; once
// there is something to lose it asks first ("Skip setting up?").
// Everything rides the offline-first store, so it finishes offline too
// (a picked picture needs a connection, and so does a first private space).
//
// Phone: the top row is a flow's (the mark, or Back; the segmented progress
// and "1 of 3", as New tracker's bar; Skip; under 380px the name beside the
// mark gives way to the bar, Brand's `fold`), the sync words on a line of
// their own under it while there are any (as FocusLayout's), and the flow
// foot fixed at the bottom: one full-width button on every step, what is
// picked on the line over it (spec §10.66; D0a drew no bar, and "4 picked"
// beside a narrow Next). Desktop: the light FocusBar (Skip · Welcome ·
// 1 of 3) over one centred surface panel on the canvas, the foot at its
// bottom (DD1's card ring, as the sign-in pages and Settings do).
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { Button, FocusBar, Icons, Progress, ResponsiveSheet, ScrollFoot } from '../../ui'
import { useShortcuts } from '../../app/keyboard.js'
import { checkinPath, go } from '../../app/nav.js'
import { stepTransition } from '../../app/viewTransitions.js'
import SyncStatus from '../../app/SyncStatus.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { usePersonalKeeps } from '../../hooks/usePersonalKeeps.js'
import { useBskyGraph } from '../../hooks/useBskyGraph.js'
import { useAppSuggestions } from '../../hooks/useAppSuggestions.js'
import { commitOnboardingProfile, useProfileDraft } from '../../hooks/useProfileDraft.js'
import { syncReminders } from '../../hooks/useReminders.js'
import { useReferralInvite } from '../../hooks/useReferralInvite.js'
import { PRIVATE_SPACE_OFFLINE } from '../../hooks/useTrackerSettings.js'
import { getPendingRef, markPendingAsked } from '../../services/referralService.js'
import {
  areaGateFor,
  areaMembersOf,
  completeOnboarding,
  createArea,
  createCheckin,
  privatePartSpace,
  seedOnboarding,
  setAreaMembers,
  setBskyGraph,
  updateCheckin,
  useDefaultVisibility,
  useTrackers,
} from '../../state/trackerStore.js'
import { closeOnboarding, openOnboarding } from '../../state/onboardingStore.js'
import { ensurePersonalSpace, getSpaceState, useSpaces } from '../../state/spaceStore.js'
import { deviceSettingsFor, getCheckinDevice, setCheckinDevice } from '../../state/checkinDevice.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import {
  alreadyTracking,
  areaWrites,
  checkinRows,
  checkinWrites,
  checkinsLine,
  checkinsToPick,
  deviceTimesWrite,
  existingCheckin,
  firstCheckin,
  joinSentence,
  libraryLockLine,
  pickedWords,
  planCheckins,
  plannedCounts,
  seedItemsFor,
  startTimes,
  stillToPick,
  visibilityFor,
  whoChoices,
} from '../../utils/firstRun.js'
import { customIdea, findIdea, ideaIndex } from '../../utils/firstRunIdeas.js'
import { pastLine } from '../../utils/appSuggestions.js'
import { pickEachWords } from '../../utils/healthData.js'
import { tooManyWords } from '../../utils/limits.js'
import { firstRunAreas, firstRunAreasLine } from '../../utils/areas.js'
import { graphSettings } from '../../utils/bskyGraph.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import { isPersonalSpaceUri } from '../../utils/fieldPrivacy.js'
import { looksFirstRun } from '../../utils/onboarding.js'
import { probeBskyProfile, profileWrite } from '../../utils/firstRunProfile.js'
import { returnPathFor } from '../auth/authWords.js'
import Brand, { APP_NAME } from '../auth/Brand.jsx'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import IdeasStep from './IdeasStep.jsx'
import InvitedStep, { LOOKUP_MS } from './InvitedStep.jsx'
import ProfileStep from './ProfileStep.jsx'
import SetupStep from './SetupStep.jsx'
import s from './FirstRun.module.css'

const NO_IDEAS = []

export default function FirstRun() {
  const titleId = useId()
  const titleRef = useRef(null)
  const isMobile = useIsMobile()
  const { session, oauthClient } = useAuth()
  const store = useTrackers()
  const online = useOnline()
  const draft = useProfileDraft()
  useDocumentTitle(`Welcome · ${APP_NAME}`)

  useEffect(() => {
    openOnboarding()
  }, [])

  // Where finishing goes when it opens no check-in: the address a first run
  // opened on, its query too (a shared link survives sign-in: OAuth returns
  // to the whole address; the sign-in pages are '/'), or Home on a replay.
  const { pathname, search } = useLocation()
  const arrivedAt = useRef(null)
  if (arrivedAt.current === null) arrivedAt.current = looksFirstRun(store) ? returnPathFor(pathname + search) : '/'

  // What was picked, in pick order, the typed ideas, and what is still in
  // the "Something else?" field.
  const [picked, setPicked] = useState([])
  const [custom, setCustom] = useState([])
  const [typed, setTyped] = useState('')
  const [notice, setNotice] = useState('')
  // D0b's boxes: from the account's check-ins on a replay, until touched.
  const [times, setTimesState] = useState(() => startTimes(store.checkins, deviceSettingsFor))
  const timesTouched = useRef(false)
  useEffect(() => {
    if (!timesTouched.current) setTimesState(startTimes(store.checkins, deviceSettingsFor))
  }, [store.checkins])
  const setTimes = (t) => {
    timesTouched.current = true
    setTimesState(t)
  }
  const [vis, setVis] = useState({})
  // Who can see each check-in this makes, where that was said (D-50): { evening: 'space' }.
  const [checkinVis, setCheckinVis] = useState({})
  const [mode, setMode] = useState('sync')
  // Who invited them is asked first, of an account's own first run.
  const [invited, setInvited] = useState(() => looksFirstRun(store) && !!(store.pendingReferrer?.did || getPendingRef()))
  const [step, setStep] = useState(invited ? 'invited' : 'ideas')
  const [busy, setBusy] = useState(null)
  const [tried, setTried] = useState(false)
  const [confirmSkip, setConfirmSkip] = useState(false)
  // Survive a failed finish, so a retry never seeds a tracker twice, nor
  // makes an area twice (template id → the area's folder URI).
  const seeded = useRef(new Map())
  const madeAreas = useRef(new Map())
  // The name and bio the person typed themselves (not the prefill, not a
  // mode's reset): "Start fresh" writes only these.
  const typedProfile = useRef({ name: false, bio: false })

  // The Bluesky profile record (NET): 'pending' → 'found' | 'absent', or
  // 'failed' (couldn't be asked), which tries again when the device comes
  // back online and on "Try again" ('checking' meanwhile).
  const [bsky, setBsky] = useState(null)
  const [bskyStatus, setBskyStatus] = useState('pending')
  const [probeTry, setProbeTry] = useState(0)
  const statusRef = useRef(bskyStatus)
  statusRef.current = bskyStatus
  const probeRun = useRef(0)
  const ready = store.status === 'ready'
  const did = session?.did || null
  useEffect(() => {
    if (!ready || !did) return
    const st = statusRef.current
    if (st === 'found' || st === 'absent') return
    if (st === 'failed' && online === false) return
    const run = ++probeRun.current
    if (st === 'failed') setBskyStatus('checking')
    probeBskyProfile(oauthClient?.agent, did).then((r) => {
      if (run !== probeRun.current) return
      setBsky(r.record)
      setBskyStatus(r.status)
    })
  }, [ready, did, online, probeTry, oauthClient])

  // Your Bluesky follows and blocks (D-36), read while the first step is up.
  // Both start on, as "Use Bluesky" does, or on a replay as they are now;
  // `graphShown` is what the step really asked, the only thing Finish writes.
  const graph = useBskyGraph(ready)
  const graphNow = graphSettings(store.preferences?.value)
  const [graphPick, setGraphPick] = useState(null)
  const graphValue = graphPick || {
    follows: graphNow.asked ? graphNow.follows : !!graph.read?.follows.length,
    blocks: graphNow.asked ? graphNow.blocks : !!graph.read?.blocks.length,
  }
  const [graphShown, setGraphShown] = useState(false)
  useEffect(() => {
    if (step === 'you' && graph.status === 'found') setGraphShown(true)
  }, [step, graph.status])

  const hasProfile = !!draft.effective.hasCustom
  // The invite stays on the page once it has asked: answering it clears
  // state.pendingReferrer, and the answer is said where the question was.
  // The question, the inviter's name and the answer are the shared prompt's
  // (ProfileStep → settings/ReferralSheet#ReferralPrompt over
  // hooks/useReferralInvite); this keeps only the latched referrer.
  const [referrer, setReferrer] = useState(null)
  useEffect(() => {
    if (store.pendingReferrer?.did) setReferrer((r) => r || store.pendingReferrer)
  }, [store.pendingReferrer])

  const invite = useReferralInvite(referrer)
  // The invite's sender is looked up by the load, so the step may be up before
  // it knows who to write down: after LOOKUP_MS it lets them go on, and the
  // question is asked beside the profile instead. An invite from nobody the
  // network knows, or from themselves, is let go of, and the step with it.
  const [late, setLate] = useState(false)
  useEffect(() => {
    if (!invited) return undefined
    if (referrer) {
      markPendingAsked() // it can be answered now: the app won't ask again (effects/InviterPrompt.jsx)
      return undefined
    }
    const t = setTimeout(() => setLate(true), LOOKUP_MS)
    return () => clearTimeout(t)
  }, [invited, referrer])
  const nobody = invited && !referrer && !store.pendingReferrer && !getPendingRef()
  useEffect(() => {
    if (!nobody) return
    setInvited(false)
    setStep((x) => (x === 'invited' ? 'ideas' : x))
  }, [nobody])
  // Answered on a step of its own, it isn't asked or said again with the profile.
  const [askedFirst, setAskedFirst] = useState(false)
  const askLater = askedFirst ? null : referrer

  const [askedYou, setAskedYou] = useState(false)
  const showProfile = !hasProfile
  const steps = useMemo(
    () => [...(invited ? ['invited'] : []), 'ideas', ...(showProfile || (askLater && (late || !invited)) || askedYou ? ['you'] : []), 'setup'],
    [invited, late, showProfile, askLater, askedYou],
  )
  const index = Math.max(0, steps.indexOf(step))
  useEffect(() => {
    if (step === 'you') setAskedYou(true)
  }, [step])

  // What the account's other apps suggest (D-45), read while the first step
  // is up. Kept as first offered, so a pick never drops out from under
  // Finish when its tracker lands; and placed once, when it arrives: above
  // the ideas, or under them if picking had already begun.
  const apps = useAppSuggestions(ready)
  const [appIdeas, setAppIdeas] = useState(null)
  const begun = step !== 'ideas' ? false : picked.length > 0 || typed.trim() !== ''
  useEffect(() => {
    if (apps.status !== 'ready' || !apps.suggestions.length) return
    setAppIdeas((cur) => cur || { list: apps.suggestions, at: begun ? 'below' : 'top' })
    // `begun` is read as it stands when the suggestions arrive.
  }, [apps.status, apps.suggestions])
  const suggested = appIdeas?.list || NO_IDEAS

  const index_ = useMemo(() => ideaIndex(custom, suggested), [custom, suggested])
  const ideas = picked.map((id) => index_.get(id)).filter(Boolean)
  const have = useCallback((i) => !!alreadyTracking(i, store.trackers), [store.trackers])
  const defaultVis = useDefaultVisibility()
  // A private space is a choice only where spaces work on this account (and
  // never for Books, Films or Coffee): utils/firstRun.js#whoChoices.
  const spaces = !!useSpaces().supported
  const choicesOf = (i) => whoChoices(i, { spaces })
  const visibilityOf = (i) => visibilityFor(i, vis[i.id], defaultVis, { spaces })
  // A health pick has no start: finishing waits until each is answered (D-35).
  const unpicked = stillToPick(ideas, visibilityOf, have)
  const missingId = `${titleId}-missing`
  // Kept in a space: one chosen for it here, or one a replay already has in
  // one. Its check-in is private with it, where that can be kept (D-50), and
  // there a new check-in can be kept private by its own choice too.
  const privateOk = usePersonalKeeps('checkins', 'checkin')
  const inSpace = (i) => {
    const t = alreadyTracking(i, store.trackers)
    if (!t) return visibilityOf(i) === 'space'
    return isSpaceUri(t.uri) && (isPersonalSpaceUri(t.uri) || 'group')
  }
  const plan = planCheckins(ideas, times, { inSpace, privateOk, config: store.checkins, chosen: checkinVis })
  // A check-in said private where that can't be kept any more: asked again.
  const unsaid = checkinsToPick(plan)
  const areas = useMemo(() => firstRunAreas(ideas), [ideas])
  const sentence = joinSentence(plan)
  const existingUris = useMemo(() => {
    const m = new Map()
    for (const i of ideas) {
      const t = alreadyTracking(i, store.trackers)
      if (t) m.set(i.id, t.uri)
    }
    return m
  }, [ideas, store.trackers])
  const first = firstCheckin(plan, new Date(), { counts: plannedCounts(plan, existingUris, store.checkins) })

  // More new ones than the free limit leaves room for (D-43): said when Next is pressed.
  const fresh = ideas.filter((i) => !have(i)).length
  const over = store.room.trackers !== null && fresh > store.room.trackers ? tooManyWords(fresh, store.room.trackers) : ''

  // A new step takes focus on its heading, from the top.
  const moved = useRef(false)
  useEffect(() => {
    if (!moved.current) {
      moved.current = true
      return
    }
    window.scrollTo(0, 0)
    titleRef.current?.focus({ preventScroll: true })
  }, [step])

  const toggle = (i, on) => {
    setTried(false)
    setPicked((p) => (on ? (p.includes(i.id) ? p : [...p, i.id]) : p.filter((x) => x !== i.id)))
  }
  // Typed words: the idea they already name, else a new yes or no. Returns
  // the idea now picked, or null (nothing typed, or already tracked).
  const addTyped = (text) => {
    const idea = findIdea(text, index_) || customIdea(text)
    if (!idea) return null
    if (have(idea)) {
      setNotice(`You already track ${idea.label}.`)
      return null
    }
    setNotice('')
    setTried(false)
    if (!index_.has(idea.id)) setCustom((c) => (c.some((x) => x.id === idea.id) ? c : [...c, idea]))
    setPicked((p) => (p.includes(idea.id) ? p : [...p, idea.id]))
    setTyped('')
    return idea
  }

  const finishWith = async (fn, which) => {
    if (busy) return
    setBusy(which)
    try {
      // false: it stopped before writing anything and said why, so the step stays.
      if ((await fn()) === false) {
        setBusy(null)
        return
      }
    } catch (e) {
      console.warn('first run: finishing failed', e)
      pushToast('Couldn’t finish setting up. Your picks are still here, so try again.', 'error')
      setBusy(null)
      return
    }
    closeOnboarding()
  }

  const skip = () =>
    finishWith(async () => {
      await completeOnboarding()
    }, 'skip')

  // Something a skip would throw away: a pick, typed words, the profile.
  const hasWork = () =>
    picked.length > 0 || typed.trim() !== '' || typedProfile.current.name || typedProfile.current.bio || draft.avatar.draft instanceof File
  const requestSkip = () => {
    if (busy) return
    if (hasWork()) setConfirmSkip(true)
    else skip()
  }

  const finish = (open) => {
    if (unpicked.length || unsaid.length) {
      setTried(true)
      document.querySelector('[data-screen="first-run"] select[data-unpicked]')?.focus()
      return
    }
    finishWith(async () => {
      const now = new Date()
      // The trackers a replay, or an earlier try, already has: none is made again.
      const uris = new Map(seeded.current)
      const skipIds = new Set(uris.keys())
      for (const i of ideas) {
        const t = alreadyTracking(i, store.trackers)
        if (t && !uris.has(i.id)) {
          uris.set(i.id, t.uri)
          skipIds.add(i.id)
        }
      }
      const visibility = Object.fromEntries(ideas.map((i) => [i.id, visibilityOf(i)]))
      // 0. The private space, for the picks kept in one and for a new check-in
      // kept there: made on first use, over the network, before anything is
      // written (as New tracker does). Without it Finish stops here: one
      // chosen private is never made in the public repo.
      let space = null
      const privateCheckin = plan.checkins.some((c) => c.private && !existingCheckin(store.checkins, c.id))
      if (privateCheckin || ideas.some((i) => !skipIds.has(i.id) && visibility[i.id] === 'space')) {
        space = getSpaceState().personal || null
        if (!space && online === false) {
          pushToast(PRIVATE_SPACE_OFFLINE, 'error')
          return false
        }
        if (!space) space = await ensurePersonalSpace()
        if (!space) {
          // It said why, unless spaces stopped working here: then the pick
          // is open again, and the foot asks for it.
          setTried(true)
          return false
        }
      }
      // 1. The profile ("Use Bluesky" writes nothing).
      if (showProfile) {
        const m = bsky ? mode : 'fresh'
        await commitOnboardingProfile({
          mode: m,
          ...profileWrite(m, draft, typedProfile.current),
          avatarDraft: draft.avatar.draft,
          bsky,
          oauthClient,
        })
      }
      // Whether Bluesky's follows and blocks count here, when it was asked
      // and changes something.
      if (graphShown && (graphValue.follows !== graphNow.follows || graphValue.blocks !== graphNow.blocks)) await setBskyGraph(graphValue, graph.read)
      // 2. The trackers, each once (a replay keeps what it has).
      const items = seedItemsFor(ideas, visibility, { now, skip: skipIds, space })
      for (const it of items) {
        const [t] = await seedOnboarding([it], [])
        if (!t?.uri) break // no room for the rest (D-43), and the store said so
        uris.set(it.id, t.uri)
        seeded.current.set(it.id, t.uri)
      }
      // 3. The areas, each once: a new one made quietly (no toast, no icon,
      // no description), or the one a replay already has under that name
      // extended with the trackers it doesn't hold yet. A private tracker
      // waits for that area's part to be read, so it is left out here rather
      // than refused out loud.
      for (const w of areaWrites(areas, uris, { folders: store.folders, partSpace: privatePartSpace() })) {
        if (madeAreas.current.has(w.templateId)) continue
        if (w.into) {
          const { order } = areaMembersOf(w.into)
          const ready = areaGateFor(w.into) === 'ready'
          const add = w.members.filter((u) => !order.includes(u) && (ready || !isSpaceUri(u)))
          if (add.length) await setAreaMembers(w.into, [...order, ...add])
          madeAreas.current.set(w.templateId, w.into.uri)
        } else {
          const made = await createArea({ name: w.name, members: w.members }, { quiet: true })
          if (made?.uri) madeAreas.current.set(w.templateId, made.uri)
        }
      }
      // 4. The check-ins, and this device's times for them: a new one gets
      // its time; an existing one only a changed time, and only when its
      // schedule is `times`.
      const ids = {}
      const resend = []
      for (const w of checkinWrites(plan, uris, store.checkins)) {
        let id = w.id
        const had = w.op === 'update' ? existingCheckin(store.checkins, w.planId) : null
        if (w.op === 'create') {
          const made = await createCheckin({ id: w.id, name: w.name, trackers: w.trackers, schedule: { kind: 'times', count: 1 }, private: !!w.private })
          if (!made) continue
          id = made.id
        } else if (w.added) {
          await updateCheckin(w.id, { trackers: w.trackers })
        }
        const cur = deviceSettingsFor(id)
        const nextTimes = deviceTimesWrite(w, had, cur.times)
        if (nextTimes) {
          setCheckinDevice(id, { times: nextTimes })
          if (had && cur.remind) resend.push(had)
        }
        ids[w.planId] = id
      }
      // A reminder this device has on follows its new time (quiet; never throws).
      if (resend.length && did) {
        syncReminders({ oauthClient, did, checkins: resend, deviceSnap: getCheckinDevice(), pausedUntil: store.checkins?.value?.pausedUntil || null, known: false })
      }
      // 5. Done: it never shows again, here or on another device.
      await completeOnboarding()
      const target = open && first ? ids[first.id] || null : null
      const landing = arrivedAt.current || '/'
      // Over a shared link the check-in is pushed, so leaving it goes back to the link.
      if (target) go(checkinPath(target), { replace: landing === '/' })
      else go(landing, { replace: true })
    }, open ? 'checkin' : 'home')
  }

  const next = () => {
    if (step === 'ideas') {
      // Words still in the field count as a pick (Enter wasn't needed).
      let n = ideas.length
      let more = fresh
      if (typed.trim()) {
        const idea = addTyped(typed)
        if (idea && !picked.includes(idea.id)) {
          n += 1
          more += 1
        }
      }
      if (!n || (store.room.trackers !== null && more > store.room.trackers)) {
        setTried(true)
        return
      }
    }
    setTried(false)
    stepTransition('forward', () => setStep(steps[index + 1]))
  }
  const back = index > 0 ? () => stepTransition('back', () => setStep(steps[index - 1])) : null

  // Esc is the way out on desktop, where Skip shows it (not while typing,
  // and not under the confirm, which owns its own Esc).
  useShortcuts({ Escape: busy || isMobile ? undefined : requestSkip })

  const count = `${index + 1} of ${steps.length}`
  const exitLabel = 'Skip setting up. You can do it later from Settings'

  const stepDraft = {
    ...draft,
    setDisplayName: (v) => {
      typedProfile.current.name = true
      draft.setDisplayName(v)
    },
    setDescription: (v) => {
      typedProfile.current.bio = true
      draft.setDescription(v)
    },
  }

  const settle = async (answer) => {
    const r = await (answer === 'yes' ? invite.yes() : invite.no())
    if (!r || r.error) return // the step says why
    setAskedFirst(true)
    pushToast(r.words, 'info', 4000)
    next()
  }

  const stepBody =
    step === 'invited' ? (
      <InvitedStep titleId={titleId} titleRef={titleRef} invite={invite} late={late} />
    ) : step === 'ideas' ? (
      <IdeasStep
        titleId={titleId}
        titleRef={titleRef}
        picked={picked}
        onToggle={toggle}
        custom={custom}
        typed={typed}
        onTyped={(v) => {
          setTyped(v)
          if (notice) setNotice('')
        }}
        onAdd={addTyped}
        notice={notice}
        have={have}
        suggestions={suggested.filter((i) => !have(i))}
        suggestionsAt={appIdeas?.at}
      />
    ) : step === 'you' ? (
      <ProfileStep
        titleId={titleId}
        titleRef={titleRef}
        showProfile={showProfile}
        bsky={bsky}
        bskyStatus={bskyStatus}
        onRetryBsky={() => setProbeTry((n) => n + 1)}
        mode={mode}
        onMode={(m) => {
          setMode(m)
          if (m === 'import' && bsky) {
            draft.setDisplayName(bsky.displayName || session?.displayName || '')
            draft.setDescription(bsky.description || '')
            draft.avatar.reset()
          } else if (m === 'fresh') {
            // Blank fields (a blank one keeps Bluesky's), and the Bluesky
            // picture until another is chosen: what Finish will really show.
            draft.setDisplayName('')
            draft.setDescription('')
            draft.avatar.reset()
            typedProfile.current = { name: false, bio: false }
          } else {
            draft.avatar.reset()
          }
        }}
        draft={stepDraft}
        session={session}
        referrer={askLater}
        online={online !== false}
        graph={graph}
        graphSettings={graphNow}
        graphValue={graphValue}
        onGraph={setGraphPick}
      />
    ) : (
      <SetupStep
        titleId={titleId}
        titleRef={titleRef}
        ideas={ideas}
        times={times}
        onTimes={setTimes}
        sentence={sentence}
        privacyLine={checkinsLine(plan)}
        areaLine={firstRunAreasLine(areas, { kept: ideas })}
        pastLine={pastLine(ideas.filter((i) => !have(i)))}
        lockLine={libraryLockLine(ideas, { spaces })}
        visibilityOf={visibilityOf}
        onVisibility={(i, v) => setVis((x) => ({ ...x, [i.id]: v }))}
        choicesOf={choicesOf}
        checkins={checkinRows(plan)}
        onCheckin={(id, v) => setCheckinVis((x) => ({ ...x, [id]: v }))}
        missing={unpicked}
        missingCheckins={unsaid}
        missingId={tried ? missingId : undefined}
      />
    )

  let foot
  if (step === 'invited') {
    foot = (
      <div className={s.footRow}>
        {!isMobile && <span className={s.count} />}
        {invite.answer || (late && !referrer) ? (
          <Button onClick={next} full={isMobile} className={isMobile ? undefined : s.next}>
            Next
          </Button>
        ) : (
          <>
            <Button variant="secondary" onClick={() => settle('no')} disabled={!referrer || invite.busy}>
              No thanks
            </Button>
            <Button full={isMobile} busy={invite.busy} busyLabel="Saving" onClick={() => settle('yes')} disabled={!referrer} className={isMobile ? undefined : s.next}>
              Yes, they did
            </Button>
          </>
        )}
      </div>
    )
  } else if (step === 'ideas') {
    const ask = !tried ? '' : ideas.length ? over : 'Pick one or more to go on, or skip for now.'
    foot = (
      <>
        {/* Always there, so a reader hears the words when they arrive. On a
            phone it is also where the count is, over the one button. */}
        <p className={s.footNote} role="status">
          {isMobile ? ask || pickedWords(ideas.length) : ask}
        </p>
        <div className={s.footRow}>
          {!isMobile && back && (
            <Button variant="outline" onClick={back}>
              Back
            </Button>
          )}
          {!isMobile && (
            <span className={s.count} role="status">
              {pickedWords(ideas.length)}
            </span>
          )}
          <Button onClick={next} full={isMobile} className={isMobile ? undefined : s.next}>
            Next
          </Button>
        </div>
      </>
    )
  } else if (step === 'you') {
    foot = (
      <div className={s.footRow}>
        {!isMobile && (
          <Button variant="outline" onClick={back}>
            Back
          </Button>
        )}
        {!isMobile && <span className={s.count} />}
        <Button onClick={next} full={isMobile} className={isMobile ? undefined : s.next}>
          Next
        </Button>
      </div>
    )
  } else {
    foot = (
      <>
        <p id={missingId} className={s.footNote} role="status">
          {tried ? pickEachWords([...unsaid, ...unpicked].map((i) => i.label)) : ''}
        </p>
        <div className={s.footRow}>
          {!isMobile && (
            <Button variant="outline" onClick={back} disabled={!!busy}>
              Back
            </Button>
          )}
          {first ? (
            <>
              <Button variant="secondary" size="lg" className={s.notNow} busy={busy === 'home'} busyLabel="Setting up" onClick={() => finish(false)}>
                Not now
              </Button>
              <Button full sub={first.sub} busy={busy === 'checkin'} busyLabel="Setting up" onClick={() => finish(true)}>
                First check-in
              </Button>
            </>
          ) : (
            <Button full busy={busy === 'home'} busyLabel="Setting up" onClick={() => finish(false)}>
              Done
            </Button>
          )}
        </div>
      </>
    )
  }

  return (
    <main id="main" data-screen="first-run" tabIndex={-1} aria-labelledby={titleId} className={s.screen}>
      {isMobile ? (
        <header className={s.top}>
          {back ? (
            <button type="button" className={s.back} onClick={back}>
              <Icons.chevronLeft size={22} />
              Back
            </button>
          ) : (
            <span className={s.brand}>
              <Brand size="sm" fold />
            </span>
          )}
          <Progress
            className={s.topBar}
            surface="light"
            layout="phone"
            total={steps.length}
            current={index + 1}
            ariaLabel="Setting up progress"
            valueText={`Step ${index + 1} of ${steps.length}`}
            showCount
            countText={count}
          />
          <Button variant="text" size="sm" className={s.skip} onClick={requestSkip} aria-label={exitLabel} busy={busy === 'skip'} disabled={!!busy && busy !== 'skip'}>
            Skip
          </Button>
          <span className={s.topSync}>
            <SyncStatus layout="phone" />
          </span>
        </header>
      ) : (
        <FocusBar surface="light" layout="desktop" exit={{ label: 'Skip', ariaLabel: exitLabel, onClick: requestSkip, kbd: 'Esc' }} title="Welcome" step={count} linkAs={Link} />
      )}
      {!isMobile && (
        <div className={s.sync}>
          <SyncStatus layout="phone" />
        </div>
      )}
      <div className={s.body}>
        <div className={s.content} data-step>
          {stepBody}
        </div>
        {/* On each step, while a lot is hidden under it, an arrow says so. */}
        <ScrollFoot className={s.foot} hint={step}>
          {foot}
        </ScrollFoot>
      </div>
      <ResponsiveSheet
        open={confirmSkip}
        onClose={() => setConfirmSkip(false)}
        title="Skip setting up?"
        description="Your picks won’t be saved. You can set up later from Settings."
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirmSkip(false)}>
              Keep going
            </Button>
            <Button
              full
              data-final=""
              onClick={() => {
                setConfirmSkip(false)
                skip()
              }}
            >
              Skip
            </Button>
          </>
        }
      />
    </main>
  )
}
