// First run (plan P6.2; artboards D0a, D0b; data-map §6.13). The root's gate
// shows it, in FocusLayout, while utils/onboarding.js#needsOnboarding holds
// or a replay is open (state/onboardingStore.js); it is not a route. It
// latches itself open on mount (openOnboarding), so the gate cannot swap it
// out from under the person while it seeds trackers.
//
// Steps, in this screen's state (Back and the count move between them):
//   1 ideas   D0a: what to keep track of (IdeasStep)
//   2 you     how friends see you, and a pending invite (ProfileStep); left
//             out on a replay that already has a profile and no invite
//   3 setup   D0b: when to check in, and who sees each one (SetupStep)
// Finish ("First check-in" or "Not now"; "Done" with no check-in) writes, in
// order: the profile (commitOnboardingProfile; nothing for "Use Bluesky"),
// the trackers (seedOnboarding, with the question and the visibility chosen,
// through the New tracker producer: utils/firstRun.js#seedItemsFor), the
// Morning and Evening `times` check-ins with their trackers (createCheckin,
// or the existing one extended on a replay) and this device's times
// (setCheckinDevice), then completeOnboarding, and opens the check-in or
// Home. Skip, on every step (Esc on desktop), only completes onboarding.
// Everything rides the offline-first store, so it finishes offline too
// (a picked picture is the one thing that needs a connection).
//
// Phone: D0a's top row (the mark, or Back, then "1 of 3" and Skip) and the
// flow foot fixed at the bottom. Desktop: the light FocusBar (Skip · Welcome ·
// 1 of 3) over one centred column with the foot under it.
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, FocusBar, Icons } from '../../ui'
import { useShortcuts } from '../../app/keyboard.js'
import { checkinPath, go } from '../../app/nav.js'
import SyncStatus from '../../app/SyncStatus.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { commitOnboardingProfile, useProfileDraft } from '../../hooks/useProfileDraft.js'
import {
  completeOnboarding,
  createCheckin,
  getBskyProfileRecord,
  seedOnboarding,
  updateCheckin,
  useTrackers,
} from '../../state/trackerStore.js'
import { closeOnboarding, openOnboarding } from '../../state/onboardingStore.js'
import { deviceSettingsFor, setCheckinDevice } from '../../state/checkinDevice.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import {
  CHECKIN_TIMES,
  alreadyTracking,
  checkinWrites,
  firstCheckin,
  joinSentence,
  pickedWords,
  planCheckins,
  plannedCounts,
  seedItemsFor,
  startVisibility,
} from '../../utils/firstRun.js'
import { ideaIndex } from '../../utils/firstRunIdeas.js'
import Brand from '../auth/Brand.jsx'
import IdeasStep from './IdeasStep.jsx'
import ProfileStep from './ProfileStep.jsx'
import SetupStep from './SetupStep.jsx'
import s from './FirstRun.module.css'

function startTimes() {
  const t = (k) => deviceSettingsFor(CHECKIN_TIMES[k].id).times[0] || CHECKIN_TIMES[k].time
  return { evening: { on: true, time: t('evening') }, morning: { on: false, time: t('morning') } }
}

export default function FirstRun() {
  const titleId = useId()
  const titleRef = useRef(null)
  const isMobile = useIsMobile()
  const { session, oauthClient } = useAuth()
  const store = useTrackers()
  const { online } = useSync()
  const draft = useProfileDraft()

  useEffect(() => {
    openOnboarding()
  }, [])

  // What was picked, in pick order, and the typed ideas.
  const [picked, setPicked] = useState([])
  const [custom, setCustom] = useState([])
  const [times, setTimes] = useState(startTimes)
  const [vis, setVis] = useState({})
  const [mode, setMode] = useState('sync')
  const [step, setStep] = useState('ideas')
  const [busy, setBusy] = useState(null)
  const [tried, setTried] = useState(false)
  // Survives a failed finish, so a retry never seeds a tracker twice.
  const seeded = useRef(new Map())

  // The Bluesky profile record (NET; null when absent, offline or failed).
  const [bsky, setBsky] = useState(null)
  const [bskyProbed, setBskyProbed] = useState(false)
  const ready = store.status === 'ready'
  useEffect(() => {
    if (!ready || bskyProbed) return undefined
    let live = true
    getBskyProfileRecord().then((r) => {
      if (!live) return
      setBsky(r || null)
      setBskyProbed(true)
    })
    return () => {
      live = false
    }
  }, [ready, bskyProbed])
  useEffect(() => {
    if (bskyProbed && !bsky) setMode('fresh')
  }, [bskyProbed, bsky])

  const hasProfile = !!draft.effective.hasCustom
  // The invite stays on the page once it has asked: answering it clears
  // state.pendingReferrer, and the answer is said where the question was.
  const [referrer, setReferrer] = useState(null)
  useEffect(() => {
    if (store.pendingReferrer?.did) setReferrer((r) => r || store.pendingReferrer)
  }, [store.pendingReferrer])
  const [askedYou, setAskedYou] = useState(false)
  const showProfile = !hasProfile
  const steps = useMemo(() => ['ideas', ...(showProfile || referrer || askedYou ? ['you'] : []), 'setup'], [showProfile, referrer, askedYou])
  const index = Math.max(0, steps.indexOf(step))
  useEffect(() => {
    if (step === 'you') setAskedYou(true)
  }, [step])

  const index_ = useMemo(() => ideaIndex(custom), [custom])
  const ideas = picked.map((id) => index_.get(id)).filter(Boolean)
  const have = useCallback((i) => !!alreadyTracking(i, store.trackers), [store.trackers])
  const defaultVis = store.preferences?.value?.defaultVisibility
  const visibilityOf = (i) => vis[i.id] || startVisibility(i, defaultVis)
  const plan = planCheckins(ideas, times)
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
  const addCustom = (idea) => {
    setTried(false)
    if (!custom.some((c) => c.id === idea.id) && !index_.has(idea.id)) setCustom((c) => [...c, idea])
    setPicked((p) => (p.includes(idea.id) ? p : [...p, idea.id]))
  }

  const finishWith = async (fn, which) => {
    if (busy) return
    setBusy(which)
    try {
      await fn()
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

  const finish = (open) =>
    finishWith(async () => {
      const now = new Date()
      // 1. The profile ("Use Bluesky" writes nothing).
      if (showProfile) {
        await commitOnboardingProfile({
          mode: bsky ? mode : 'fresh',
          displayName: draft.displayName,
          description: draft.description,
          avatarDraft: draft.avatar.draft,
          bsky,
          oauthClient,
        })
      }
      // 2. The trackers, each once (a replay keeps what it has).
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
      const items = seedItemsFor(ideas, visibility, { now, skip: skipIds })
      for (const it of items) {
        const [t] = await seedOnboarding([it], [])
        if (t?.uri) {
          uris.set(it.id, t.uri)
          seeded.current.set(it.id, t.uri)
        }
      }
      // 3. The check-ins, and this device's times for them.
      const ids = {}
      for (const w of checkinWrites(plan, uris, store.checkins)) {
        let id = w.id
        if (w.op === 'create') {
          const made = await createCheckin({ id: w.id, name: w.name, trackers: w.trackers, schedule: { kind: 'times', count: 1 } })
          if (!made) continue
          id = made.id
        } else if (w.added) {
          await updateCheckin(w.id, { trackers: w.trackers })
        }
        setCheckinDevice(id, { times: [w.time] })
        ids[w.planId] = id
      }
      // 4. Done: it never shows again, here or on another device.
      await completeOnboarding()
      const target = open && first ? ids[first.id] || null : null
      go(target ? checkinPath(target) : '/', { replace: true })
    }, open ? 'checkin' : 'home')

  const next = () => {
    if (step === 'ideas' && !ideas.length) {
      setTried(true)
      return
    }
    setStep(steps[index + 1])
  }
  const back = index > 0 ? () => setStep(steps[index - 1]) : null

  // Esc is the way out on desktop, where Skip shows it (not while typing).
  useShortcuts({ Escape: busy ? undefined : skip })

  const count = `${index + 1} of ${steps.length}`
  const exitLabel = 'Skip setting up. You can do it later from Settings'

  const stepBody =
    step === 'ideas' ? (
      <IdeasStep titleId={titleId} titleRef={titleRef} picked={picked} onToggle={toggle} custom={custom} onAddCustom={addCustom} have={have} />
    ) : step === 'you' ? (
      <ProfileStep
        titleId={titleId}
        titleRef={titleRef}
        showProfile={showProfile}
        bsky={bsky}
        bskyProbed={bskyProbed}
        mode={mode}
        onMode={(m) => {
          setMode(m)
          if (m === 'import' && bsky) {
            draft.setDisplayName(bsky.displayName || session?.displayName || '')
            draft.setDescription(bsky.description || '')
            draft.avatar.reset()
          } else if (m === 'fresh') {
            draft.setDisplayName('')
            draft.setDescription('')
            draft.avatar.remove()
          }
        }}
        draft={draft}
        session={session}
        referrer={referrer}
        online={online !== false}
      />
    ) : (
      <SetupStep
        titleId={titleId}
        titleRef={titleRef}
        ideas={ideas}
        times={times}
        onTimes={setTimes}
        sentence={sentence}
        visibilityOf={visibilityOf}
        onVisibility={(i, v) => setVis((x) => ({ ...x, [i.id]: v }))}
      />
    )

  let foot
  if (step === 'ideas') {
    foot = (
      <>
        {tried && !ideas.length && (
          <p className={s.footNote} role="status">
            Pick one or more to go on, or skip for now.
          </p>
        )}
        <div className={s.footRow}>
          {!isMobile && back && (
            <Button variant="outline" onClick={back}>
              Back
            </Button>
          )}
          <span className={s.count} role="status">
            {pickedWords(ideas.length)}
          </span>
          <Button onClick={next} className={s.next}>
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
        <span className={s.count} />
        <Button onClick={next} className={s.next}>
          Next
        </Button>
      </div>
    )
  } else {
    foot = (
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
              <Brand size="sm" />
            </span>
          )}
          <span className={s.topEnd}>
            <span className={s.step}>{count}</span>
            <Button variant="text" size="sm" className={s.skip} onClick={skip} aria-label={exitLabel} busy={busy === 'skip'} disabled={!!busy && busy !== 'skip'}>
              Skip
            </Button>
          </span>
        </header>
      ) : (
        <FocusBar surface="light" layout="desktop" exit={{ label: 'Skip', ariaLabel: exitLabel, onClick: skip, kbd: 'Esc' }} title="Welcome" step={count} linkAs={Link} />
      )}
      <div className={s.sync}>
        <SyncStatus layout="phone" />
      </div>
      <div className={s.body}>
        <div className={s.content}>{stepBody}</div>
        <div className={s.foot}>{foot}</div>
      </div>
    </main>
  )
}
