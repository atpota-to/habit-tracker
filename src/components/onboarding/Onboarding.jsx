import { useEffect, useMemo, useRef, useState } from 'react'
import { motion, AnimatePresence } from 'motion/react'
import { BarChart3, ArrowLeft, ArrowRight, Star, PartyPopper } from 'lucide-react'
import { PERSONAS, ESSENTIALS, getPreset, buildPresetFields } from '../../constants/onboardingPresets.js'
import { seedOnboarding, completeOnboarding, useTrackers } from '../../state/trackerStore.js'
import { openOnboarding, closeOnboarding } from '../../state/onboardingStore.js'
import ReferralInvitePrompt from '../ReferralInvitePrompt.jsx'
import AtmosphereExplainer from './AtmosphereExplainer.jsx'
import ProfileStep from './ProfileStep.jsx'
import PersonaGrid from './PersonaGrid.jsx'
import PersonaTrackerList from './PersonaTrackerList.jsx'
import { FOCUS } from '../../utils/motion.js'

// Steps that show the progress dots (Done is a terminal outro, not counted).
const FLOW_STEPS = 5 // welcome · atmosphere · profile · personas · review
const STEP = { WELCOME: 0, ATMOSPHERE: 1, PROFILE: 2, PERSONAS: 3, REVIEW: 4, DONE: 5 }

// Step-to-step transition: each wizard step resolves into focus (the shared
// FOCUS move) — the name RISE is historical.
const RISE = FOCUS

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

  // Lock body scroll while the wizard owns the screen.
  useEffect(() => {
    const prev = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      document.body.style.overflow = prev
    }
  }, [])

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

  return (
    <div className="ob" role="dialog" aria-modal="true" aria-label="Welcome">
      <div className="ob-glow" aria-hidden="true" />

      <div className="ob-bar">
        {step < STEP.DONE ? (
          <div className="ob-dots" aria-hidden="true">
            {Array.from({ length: FLOW_STEPS }).map((_, i) => (
              <span key={i} className={`ob-dot${i === step ? ' ob-dot-on' : ''}${i < step ? ' ob-dot-done' : ''}`} />
            ))}
          </div>
        ) : (
          <span />
        )}
        {step < STEP.DONE && (
          <button type="button" className="ob-skip" onClick={skip}>
            Skip
          </button>
        )}
      </div>

      <div className="ob-scroll">
        <AnimatePresence mode="wait" initial={false}>
          <motion.div key={step} className="ob-step" {...RISE}>
            {step === STEP.WELCOME && (
              <div className="ob-hero">
                <div className="ob-mark"><BarChart3 size={30} strokeWidth={2.25} /></div>
                <h1 className="ob-title">{pendingReferrer ? 'Welcome — you were invited!' : 'Welcome to tracker'}</h1>
                <p className="ob-sub">
                  Track habits, daily goals, and numbers like sleep, weight, or savings,
                  on your own or with friends. Setup takes about a minute.
                </p>
                {/* Tailored for referred users: who invited them + accept/follow.
                    Renders nothing when there's no pending invite. */}
                {pendingReferrer && (
                  <div style={{ width: '100%', marginTop: 8 }}>
                    <ReferralInvitePrompt />
                  </div>
                )}
              </div>
            )}

            {step === STEP.ATMOSPHERE && (
              <div className="ob-body">
                <h1 className="ob-title">Your data, your account</h1>
                <p className="ob-sub">Where your trackers are stored, and who can see them.</p>
                <AtmosphereExplainer />
              </div>
            )}

            {step === STEP.PROFILE && <ProfileStep ref={profileRef} />}

            {step === STEP.PERSONAS && (
              <div className="ob-body">
                <h1 className="ob-title">What do you want to track?</h1>
                <p className="ob-sub">
                  Pick any that fit. We’ll suggest trackers for each; you can edit or remove
                  them, and add your own later.
                </p>
                <PersonaGrid selected={selected} onToggle={togglePersona} />
                <button
                  type="button"
                  className={`ob-essentials${essentials ? ' ob-essentials-on' : ''}`}
                  onClick={() => setEssentials((v) => !v)}
                  aria-pressed={essentials}
                >
                  <Star size={15} />
                  {essentials ? 'Essentials added' : 'Or start with a few essentials'}
                </button>
              </div>
            )}

            {step === STEP.REVIEW && (
              <div className="ob-body">
                <h1 className="ob-title">Your starter trackers</h1>
                <p className="ob-sub">
                  Keep the ones you want. Turn any group into a folder. You can edit or
                  delete a tracker later.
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
                  <p className="muted">Go back and pick a persona to see recommendations.</p>
                )}
              </div>
            )}

            {step === STEP.DONE && (
              <div className="ob-hero">
                <div className="ob-mark ob-mark-done"><PartyPopper size={30} strokeWidth={2.25} /></div>
                <h1 className="ob-title">You’re all set</h1>
                <p className="ob-sub">
                  {addedCount > 0
                    ? `Added ${addedCount} tracker${addedCount === 1 ? '' : 's'}. Tap one to log your first entry.`
                    : 'No trackers yet. Tap the + button to log, or make one whenever you like.'}
                </p>
              </div>
            )}
          </motion.div>
        </AnimatePresence>
      </div>

      <div className="ob-foot">
        <div className="ob-foot-inner">
        {step === STEP.WELCOME && (
          <button className="btn btn-primary btn-lg btn-block" onClick={() => setStep(STEP.ATMOSPHERE)}>
            Get started <ArrowRight size={17} />
          </button>
        )}

        {step === STEP.ATMOSPHERE && (
          <div className="ob-foot-row">
            <button className="btn btn-lg ob-back" onClick={() => setStep(STEP.WELCOME)}>
              <ArrowLeft size={17} />
            </button>
            <button className="btn btn-primary btn-lg grow" onClick={() => setStep(STEP.PROFILE)}>
              Got it <ArrowRight size={17} />
            </button>
          </div>
        )}

        {step === STEP.PROFILE && (
          <div className="ob-foot-row">
            <button className="btn btn-lg ob-back" onClick={() => setStep(STEP.ATMOSPHERE)} disabled={savingProfile}>
              <ArrowLeft size={17} />
            </button>
            <button className="btn btn-primary btn-lg grow" onClick={continueFromProfile} disabled={savingProfile}>
              {savingProfile ? 'Saving…' : 'Continue'} <ArrowRight size={17} />
            </button>
          </div>
        )}

        {step === STEP.PERSONAS && (
          <div className="ob-foot-row">
            <button className="btn btn-lg ob-back" onClick={() => setStep(STEP.PROFILE)}>
              <ArrowLeft size={17} />
            </button>
            <button
              className="btn btn-primary btn-lg grow"
              onClick={() => setStep(STEP.REVIEW)}
              disabled={!hasSelection}
            >
              Continue <ArrowRight size={17} />
            </button>
          </div>
        )}

        {step === STEP.REVIEW && (
          <div className="ob-foot-row">
            <button className="btn btn-lg ob-back" onClick={() => setStep(STEP.PERSONAS)} disabled={seeding}>
              <ArrowLeft size={17} />
            </button>
            <button
              className="btn btn-primary btn-lg grow"
              onClick={finish}
              disabled={enabledCount === 0 || seeding}
            >
              {seeding ? 'Adding…' : enabledCount === 0 ? 'Pick some trackers' : `Add ${enabledCount} tracker${enabledCount === 1 ? '' : 's'}`}
            </button>
          </div>
        )}

        {step === STEP.DONE && (
          <button className="btn btn-primary btn-lg btn-block" onClick={dismiss}>
            Start tracking <ArrowRight size={17} />
          </button>
        )}
        </div>
      </div>
    </div>
  )
}
