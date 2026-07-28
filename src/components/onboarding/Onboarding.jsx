import { useEffect, useMemo, useRef, useState } from 'react'
import { ArrowLeft, ArrowRight } from 'lucide-react'
import { PERSONAS, ESSENTIALS, getPreset, buildPresetFields } from '../../constants/onboardingPresets.js'
import { seedOnboarding, completeOnboarding, useTrackers } from '../../state/trackerStore.js'
import { openOnboarding, closeOnboarding } from '../../state/onboardingStore.js'
import ReferralInvitePrompt from '../ReferralInvitePrompt.jsx'
import AtmosphereExplainer from './AtmosphereExplainer.jsx'
import ProfileStep from './ProfileStep.jsx'
import PersonaGrid from './PersonaGrid.jsx'
import PersonaTrackerList from './PersonaTrackerList.jsx'
import Btn from '../grain/Btn.jsx'
import Toggle from '../grain/Toggle.jsx'
import Section from '../grain/Section.jsx'
import { Group } from '../grain/Row.jsx'

// Steps that count toward the progress line (Done is a terminal outro).
const FLOW_STEPS = 5 // welcome · atmosphere · profile · personas · review
const STEP = { WELCOME: 0, ATMOSPHERE: 1, PROFILE: 2, PERSONAS: 3, REVIEW: 4, DONE: 5 }

// De-duplicate the chosen personas' presets: each tracker is assigned to the
// first chooser (essentials first, then personas in canonical order) that
// suggests it, so it appears once in the review and seeds once.
function buildGroups(selectedIds, essentials) {
  const chosen = [
    ...(essentials ? [ESSENTIALS] : []),
    ...PERSONAS.filter((p) => selectedIds.includes(p.id)),
  ]
  const seen = new Set()
  const out = []
  for (const persona of chosen) {
    const presets = []
    for (const pid of persona.presetIds) {
      if (seen.has(pid)) continue
      const preset = getPreset(pid)
      if (!preset) continue
      seen.add(pid)
      presets.push(preset)
    }
    if (presets.length) out.push({ persona, presets })
  }
  return out
}

// Full-screen first-run wizard. Rendered by Layout when it's the user's first
// sign-in (no preferences.onboardedAt) or when replayed from Settings / the
// empty Trackers state. Always skippable; seeding rides the offline-first store.
//
// Grain: it IS a page — paper, a title, hairline sections, and one bordered
// footer that carries Back and the single forward action at the thumb. The step
// counter is a caps label, not a row of dots.
export default function Onboarding() {
  const { pendingReferrer } = useTrackers()
  const [step, setStep] = useState(STEP.WELCOME)
  const [selected, setSelected] = useState([])
  const [essentials, setEssentials] = useState(false)
  const [enabled, setEnabled] = useState(() => new Set())
  const [folders, setFolders] = useState(() => new Set())
  const [seeding, setSeeding] = useState(false)
  const [addedCount, setAddedCount] = useState(0)
  const [savingProfile, setSavingProfile] = useState(false)
  const profileRef = useRef(null)

  const groups = useMemo(() => buildGroups(selected, essentials), [selected, essentials])
  const hasSelection = groups.length > 0
  const groupIds = useMemo(() => groups.flatMap((g) => g.presets.map((p) => p.id)), [groups])
  const enabledCount = groupIds.filter((id) => enabled.has(id)).length

  // Latch the wizard open the moment it mounts. On the first-run path Layout
  // opens it from `needsOnboarding` (an empty, un-onboarded account); once we set
  // onboardingStore.open, seeding trackers or setting onboardedAt no longer
  // unmounts us, so the outro is reached on every path. Idempotent on replay.
  useEffect(() => {
    openOnboarding()
  }, [])

  // NOTE: the old wizard was a fixed overlay with its own inner scroller, so it
  // locked body scroll behind itself. In Grain the wizard IS the document — it
  // replaces the whole app (Layout returns it instead of the Shell) and scrolls
  // as one paper page. Locking body overflow here would clip the persona grid
  // and the review list, so there is deliberately no lock.

  // Each step starts at the top of the page (the old wizard got this free from
  // its inner scroller; the document scroller has to be told).
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [step])

  // Whenever the selection changes, default every suggested tracker to "on" and
  // pre-enable a folder per multi-tracker group. Resets toggles on re-selection,
  // which is fine — personas are chosen before the review.
  useEffect(() => {
    setEnabled(new Set(groupIds))
    setFolders(new Set(groups.filter((g) => g.presets.length >= 2).map((g) => g.persona.id)))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [groups])

  const togglePersona = (id) =>
    setSelected((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]))

  const togglePreset = (id) =>
    setEnabled((prev) => {
      const next = new Set(prev)
      next.has(id) ? next.delete(id) : next.add(id)
      return next
    })

  const setGroupAll = (_personaId, ids, enable) =>
    setEnabled((prev) => {
      const next = new Set(prev)
      ids.forEach((id) => (enable ? next.add(id) : next.delete(id)))
      return next
    })

  const toggleFolder = (personaId) =>
    setFolders((prev) => {
      const next = new Set(prev)
      next.has(personaId) ? next.delete(personaId) : next.add(personaId)
      return next
    })

  // Leaving the wizard (skip from any step, or "Start tracking" on the outro)
  // is the single place we stamp onboardedAt — so it won't reappear — and drop
  // the latch. Kept out of finish() so the outro stays mounted after seeding.
  // completeOnboarding merge-writes, so re-stamping on replay is harmless.
  const close = () => {
    completeOnboarding()
    closeOnboarding()
  }
  const skip = close
  const dismiss = close

  // Persist the profile choice (avatar upload + record write, or nothing for the
  // "use Bluesky" path), then advance to persona selection. Never blocks on error.
  const continueFromProfile = async () => {
    if (savingProfile) return
    setSavingProfile(true)
    try {
      await profileRef.current?.commit()
    } catch {
      // commit() already swallows its own errors; belt-and-suspenders.
    }
    setSavingProfile(false)
    setStep(STEP.PERSONAS)
  }

  // Seed the chosen trackers + folders, then advance to the outro (which stamps
  // onboardedAt when the user leaves via `close`).
  const finish = async () => {
    if (seeding) return
    setSeeding(true)
    const items = []
    const seen = new Set()
    for (const g of groups) {
      for (const p of g.presets) {
        if (!enabled.has(p.id) || seen.has(p.id)) continue
        seen.add(p.id)
        items.push({ id: p.id, substrate: p.substrate, fields: buildPresetFields(p) })
      }
    }
    const folderDefs = groups
      .filter((g) => folders.has(g.persona.id))
      .map((g) => ({
        name: g.persona.label,
        icon: g.persona.emoji,
        ids: g.presets.filter((p) => enabled.has(p.id)).map((p) => p.id),
      }))
      .filter((g) => g.ids.length >= 2)
    try {
      if (items.length) await seedOnboarding(items, folderDefs)
    } catch {
      // Writes are offline-first (queued locally), so a failure here is unusual;
      // don't trap the user — record what we attempted and move on.
    }
    setAddedCount(items.length)
    setSeeding(false)
    setStep(STEP.DONE)
  }

  // NOT a dialog. It was one when it was a fixed overlay over the app; in Grain
  // it IS the document — Layout returns it INSTEAD of the Shell, it scrolls as
  // the page, and there is deliberately no body-scroll lock. `aria-modal="true"`
  // on the whole document tells assistive tech everything else is inert when
  // nothing else exists, so it is simply a lie. It is the app shell wrapping one
  // `main` landmark, named by the step's own heading.
  return (
    <div className="g-app">
      <main className="g-page" aria-label="Getting started">
        <div className="g-spread">
          <span className="g-label">
            {step < STEP.DONE ? `Step ${step + 1} of ${FLOW_STEPS}` : 'Done'}
          </span>
          {step < STEP.DONE && (
            <Btn size="sm" variant="quiet" onClick={skip}>
              Skip
            </Btn>
          )}
        </div>

        {/* Opacity only — a value settles, it does not perform. */}
        <div key={step} className="g-fade g-mt-4">
          {step === STEP.WELCOME && (
            <>
              <h1 className="g-h1">{pendingReferrer ? 'Welcome. You were invited.' : 'Welcome to tracker'}</h1>
              <p className="g-lede g-mt-3">
                Track habits, daily goals, and numbers like sleep, weight, or savings, on your own or with
                friends. Setup takes about a minute.
              </p>
              {/* Tailored for referred users: who invited them + accept/follow.
                  Renders nothing when there's no pending invite. */}
              {pendingReferrer && (
                <div className="g-mt-4">
                  <ReferralInvitePrompt />
                </div>
              )}
            </>
          )}

          {step === STEP.ATMOSPHERE && (
            <>
              <h1 className="g-h1">Your data, your account</h1>
              <p className="g-lede g-mt-2">Where your trackers are stored, and who can see them.</p>
              <AtmosphereExplainer />
            </>
          )}

          {step === STEP.PROFILE && <ProfileStep ref={profileRef} />}

          {step === STEP.PERSONAS && (
            <>
              <h1 className="g-h1">What do you want to track?</h1>
              <p className="g-lede g-mt-2">
                Pick any that fit. We’ll suggest trackers for each; you can edit or remove them, and add your
                own later.
              </p>
              <Section label="Pick what fits">
                <PersonaGrid selected={selected} onToggle={togglePersona} />
              </Section>
              <Section label="Not sure yet">
                <Group>
                  <Toggle
                    label="Start with a few essentials"
                    sub="Sleep, water and mood, added to whatever else you pick"
                    checked={essentials}
                    onChange={setEssentials}
                    onLabel="Added"
                    offLabel="Off"
                  />
                </Group>
              </Section>
            </>
          )}

          {step === STEP.REVIEW && (
            <>
              <h1 className="g-h1">Your starter trackers</h1>
              <p className="g-lede g-mt-2">
                Keep the ones you want. Turn any group into a folder. You can edit or delete a tracker later.
              </p>
              {hasSelection ? (
                <PersonaTrackerList
                  groups={groups}
                  enabled={enabled}
                  folders={folders}
                  onTogglePreset={togglePreset}
                  onSetGroupAll={setGroupAll}
                  onToggleFolder={toggleFolder}
                />
              ) : (
                <p className="g-lede g-mt-4">Go back and pick a persona to see recommendations.</p>
              )}
            </>
          )}

          {step === STEP.DONE && (
            <>
              <h1 className="g-h1">You’re all set</h1>
              <p className="g-lede g-mt-3">
                {addedCount > 0
                  ? `Added ${addedCount} tracker${addedCount === 1 ? '' : 's'}. Tap one to log your first entry.`
                  : 'No trackers yet. Tap the + button to log, or make one whenever you like.'}
              </p>
            </>
          )}
        </div>
      </main>

      <div className="g-form-foot">
        {step === STEP.WELCOME && (
          <Btn variant="primary" size="lg" block onClick={() => setStep(STEP.ATMOSPHERE)}>
            Get started <ArrowRight size={17} />
          </Btn>
        )}

        {step === STEP.ATMOSPHERE && (
          <>
            <Btn size="lg" iconOnly icon={<ArrowLeft size={17} />} ariaLabel="Back" onClick={() => setStep(STEP.WELCOME)} />
            <Btn variant="primary" size="lg" block onClick={() => setStep(STEP.PROFILE)}>
              Got it <ArrowRight size={17} />
            </Btn>
          </>
        )}

        {step === STEP.PROFILE && (
          <>
            <Btn
              size="lg"
              iconOnly
              icon={<ArrowLeft size={17} />}
              ariaLabel="Back"
              onClick={() => setStep(STEP.ATMOSPHERE)}
              disabled={savingProfile}
            />
            <Btn variant="primary" size="lg" block onClick={continueFromProfile} disabled={savingProfile}>
              {savingProfile ? 'Saving…' : 'Continue'} <ArrowRight size={17} />
            </Btn>
          </>
        )}

        {step === STEP.PERSONAS && (
          <>
            <Btn size="lg" iconOnly icon={<ArrowLeft size={17} />} ariaLabel="Back" onClick={() => setStep(STEP.PROFILE)} />
            <Btn variant="primary" size="lg" block onClick={() => setStep(STEP.REVIEW)} disabled={!hasSelection}>
              Continue <ArrowRight size={17} />
            </Btn>
          </>
        )}

        {step === STEP.REVIEW && (
          <>
            <Btn
              size="lg"
              iconOnly
              icon={<ArrowLeft size={17} />}
              ariaLabel="Back"
              onClick={() => setStep(STEP.PERSONAS)}
              disabled={seeding}
            />
            <Btn variant="primary" size="lg" block onClick={finish} disabled={enabledCount === 0 || seeding}>
              {seeding
                ? 'Adding…'
                : enabledCount === 0
                  ? 'Pick some trackers'
                  : `Add ${enabledCount} tracker${enabledCount === 1 ? '' : 's'}`}
            </Btn>
          </>
        )}

        {step === STEP.DONE && (
          <Btn variant="primary" size="lg" block onClick={dismiss}>
            Start tracking <ArrowRight size={17} />
          </Btn>
        )}
      </div>
    </div>
  )
}
