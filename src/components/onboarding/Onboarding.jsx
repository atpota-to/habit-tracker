import { useEffect, useMemo, useRef, useState } from 'react'
import { PERSONAS, ESSENTIALS, getPreset, buildPresetFields } from '../../constants/onboardingPresets.js'
import { seedOnboarding, completeOnboarding, useTrackers } from '../../state/trackerStore.js'
import { openOnboarding, closeOnboarding } from '../../state/onboardingStore.js'
import ReferralInvitePrompt from '../ReferralInvitePrompt.jsx'
import AtmosphereExplainer from './AtmosphereExplainer.jsx'
import ProfileStep from './ProfileStep.jsx'
import PersonaGrid from './PersonaGrid.jsx'
import PersonaTrackerList from './PersonaTrackerList.jsx'
import MiniLane, { shapeOf } from './MiniLane.jsx'
import Row, { Group, Section } from '../mt/Row.jsx'
import Words from '../mt/Words.jsx'
import Btn from '../mt/Btn.jsx'
import { PageRow } from '../PageFrame.jsx'
import { useIsMobile } from '../../hooks/useIsMobile.js'

// The steps. The bar wears ONE caps noun with the step count beside it —
// "GETTING STARTED · 2 OF 5", exactly as the wizard's bar reads "NEW TRACK ·
// 1 OF 3" (§I, New-1-Kind.dc.html) — so the step's own question is free to be
// the 22px title underneath instead of repeating the label.
const STEP = { WELCOME: 0, HOW: 1, PROFILE: 2, PERSONAS: 3, REVIEW: 4, DONE: 5 }
const FLOW_STEPS = 5 // welcome · how it works · profile · personas · review
const CAPS = 'Getting started'

const YESNO = [
  { id: 'yes', label: 'Yes' },
  { id: 'no', label: 'No' },
]

// De-duplicate the chosen personas' presets: each track is assigned to the
// first chooser (essentials first, then personas in canonical order) that
// suggests it, so it appears once in the review and seeds once.
function buildGroups(selectedIds, essentials) {
  const chosen = [...(essentials ? [ESSENTIALS] : []), ...PERSONAS.filter((p) => selectedIds.includes(p.id))]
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

// ONBOARDING — MULTITRACK §G "Onboarding".
//
// Full screen: Layout returns this INSTEAD of the shell, so it renders its own
// dockless `.mt-app`, scrolls as one paper page, and draws the shell's chrome
// itself (§C.3). On a phone the bar only names it; the foot is the dock's
// action row — the step's reading at the left, the one ink action at the
// right — with a PAGE ROW under it, `‹ Back` at the left and `Skip` at the
// right, so every word you press is under the thumb; and a short step sits
// against the foot, as any short page sits against the dock, instead of
// hanging from the bar over empty paper. On desktop Skip sits in the bar at
// the left of the title, as the wizard's Cancel does, and Back in the foot.
// Six steps, each a caps noun with the step count beside it. Always
// skippable; seeding rides the offline-first store.
export default function Onboarding() {
  const { pendingReferrer } = useTrackers()
  const [step, setStep] = useState(STEP.WELCOME)
  const [selected, setSelected] = useState([])
  const [essentials, setEssentials] = useState(false)
  const [enabled, setEnabled] = useState(() => new Set())
  const [folders, setFolders] = useState(() => new Set())
  const [seeding, setSeeding] = useState(false)
  const [added, setAdded] = useState({ presets: [], folders: [] })
  const [savingProfile, setSavingProfile] = useState(false)
  const profileRef = useRef(null)
  const isMobile = useIsMobile()

  const groups = useMemo(() => buildGroups(selected, essentials), [selected, essentials])
  const hasSelection = groups.length > 0
  const groupIds = useMemo(() => groups.flatMap((g) => g.presets.map((p) => p.id)), [groups])
  const enabledCount = groupIds.filter((id) => enabled.has(id)).length

  // Latch the wizard open the moment it mounts. On the first-run path Layout
  // opens it from `needsOnboarding` (an empty, un-onboarded account); once
  // onboardingStore.open is set, seeding tracks or stamping onboardedAt no
  // longer unmounts us, so the outro is reached on every path.
  useEffect(() => {
    openOnboarding()
  }, [])

  // Each step starts at the top of the page (the document is the scroller).
  useEffect(() => {
    window.scrollTo(0, 0)
  }, [step])

  // Whenever the selection changes, default every suggested track to yes and
  // pre-enable a folder per multi-track group.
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

  // Leaving the wizard (Skip from any step, or "Start tracking" on the outro)
  // is the single place we stamp onboardedAt — so it will not reappear — and
  // drop the latch. completeOnboarding merge-writes, so replaying is harmless.
  const close = () => {
    completeOnboarding()
    closeOnboarding()
  }

  // Persist the profile choice (avatar upload + record write, or nothing at
  // all on the "use Bluesky" path), then advance. Never blocks on an error.
  const continueFromProfile = async () => {
    if (savingProfile) return
    setSavingProfile(true)
    try {
      await profileRef.current?.commit()
    } catch {
      // commit() already swallows its own errors; belt and braces.
    }
    setSavingProfile(false)
    setStep(STEP.PERSONAS)
  }

  // Seed the chosen tracks + folders, then advance to the outro.
  const finish = async () => {
    if (seeding) return
    setSeeding(true)
    const items = []
    const picked = []
    const seen = new Set()
    for (const g of groups) {
      for (const p of g.presets) {
        if (!enabled.has(p.id) || seen.has(p.id)) continue
        seen.add(p.id)
        items.push({ id: p.id, substrate: p.substrate, fields: buildPresetFields(p) })
        picked.push(p)
      }
    }
    const folderDefs = groups
      .filter((g) => folders.has(g.persona.id))
      .map((g) => ({
        // No icon: a folder is a caps divider on the board and a word in the
        // filter — nothing in Multitrack draws a folder's emoji, and nothing
        // can edit one, so seeding a field no surface reads would write data
        // the user cannot see or change.
        name: g.persona.label,
        ids: g.presets.filter((p) => enabled.has(p.id)).map((p) => p.id),
      }))
      .filter((g) => g.ids.length >= 2)
    try {
      if (items.length) await seedOnboarding(items, folderDefs)
    } catch {
      // Writes are offline-first (queued locally), so a failure here is
      // unusual; do not trap the user — record what we attempted and move on.
    }
    setAdded({ presets: picked, folders: folderDefs.map((f) => f.name) })
    setSeeding(false)
    setStep(STEP.DONE)
  }

  // The one forward action. Its label is a verb with its object on the last
  // step and the plain word everywhere else.
  const next = () => {
    if (step === STEP.WELCOME) setStep(STEP.HOW)
    else if (step === STEP.HOW) setStep(STEP.PROFILE)
    else if (step === STEP.PROFILE) continueFromProfile()
    else if (step === STEP.PERSONAS) setStep(STEP.REVIEW)
    else if (step === STEP.REVIEW) finish()
    else close()
  }
  const back = () => setStep((s) => Math.max(STEP.WELCOME, s - 1))

  // §I: a button is a VERB WITH ITS OBJECT, and the wizard's own foot reads
  // "Next: tune it" / "Create track". Each step names where Next goes.
  const nextLabel = (() => {
    if (step === STEP.DONE) return 'Start tracking'
    if (step === STEP.WELCOME) return 'Next: how it works'
    if (step === STEP.HOW) return 'Next: your profile'
    if (step === STEP.PROFILE) return savingProfile ? 'Saving…' : 'Next: what you track'
    if (step === STEP.PERSONAS) return 'Next: your first tracks'
    if (seeding) return 'Adding…'
    if (!enabledCount) return 'Finish without tracks'
    return enabledCount === 1 ? 'Add 1 track' : `Add ${enabledCount} tracks`
  })()

  // The foot's left slot is the artboards' quiet secondary: Back once there is
  // somewhere to go back to, and otherwise the step's one-line status
  // ("Chosen: Measure" / "Run · km · brick · reach 20 a week").
  const footNote =
    step === STEP.WELCOME
      ? 'Five short steps.'
      : step === STEP.DONE
        ? added.presets.length
          ? `${added.presets.length === 1 ? '1 track' : `${added.presets.length} tracks`}${
              added.folders.length === 1
                ? ' · 1 folder'
                : added.folders.length
                  ? ` · ${added.folders.length} folders`
                  : ''
            } written.`
          : 'Nothing written.'
        : null

  // NOT a dialog: it IS the document. Layout returns it instead of the shell,
  // it scrolls as the page, and there is deliberately no body-scroll lock.
  // data-dock="none" drops the dock band the page would otherwise reserve.
  return (
    <div className="mt-app" data-dock="none">
      <main className="mt-page mt-ob" aria-label="Getting started">
        {/* The wizard's bar (New-1-Kind.dc.html): the caps noun and the step
            count, a 1px ink line under. On desktop the way out sits at its
            left, as the wizard's bar reads "Cancel  NEW TRACK · 1 OF 3"; on a
            phone the bar only names the page and Skip is in the foot's page
            row, under the thumb. On the outro there is nothing left to skip —
            the tracks are written — and the foot's one action carries you in. */}
        <div className="mt-ob-head">
          {!isMobile && step < STEP.DONE ? (
            <Btn variant="text" onClick={close} ariaLabel="Skip setting up">
              Skip
            </Btn>
          ) : null}
          <span className="mt-caps--l mt-ink">
            {CAPS} · {step < STEP.DONE ? `${step + 1} of ${FLOW_STEPS}` : 'done'}
          </span>
        </div>

        {/* The step. On a phone this block sits against the foot (40-screens.css
            `.mt-ob-body`), so a short step is read and pressed where the
            thumb is. */}
        <div className="mt-ob-body">
          {step === STEP.WELCOME ? (
            <>
              <h1 className="mt-h">{pendingReferrer ? 'Welcome. You were invited.' : 'Welcome to Tracker'}</h1>
              <p className="mt-copy mt-dim mt-mt-3">
                Habits, time, notes, numbers and projects — every one of them a track that runs across your
                week. Setting up takes about a minute, and nothing here is final.
              </p>
              {/* Tailored for referred users: who invited them, and the choice
                  to accept. Renders nothing when there is no pending invite. */}
              {pendingReferrer ? (
                <div className="mt-mt-3">
                  <ReferralInvitePrompt />
                </div>
              ) : null}
              <Section label="What you get">
                <Group>
                  <Row k="Six shapes" v="From a habit to a project" />
                  <Row k="Offline" v="Log now, sync later" />
                  <Row k="Yours" v="An account and records you own" />
                </Group>
              </Section>
            </>
          ) : null}

          {step === STEP.HOW ? (
            <>
              <h1 className="mt-h mt-mb-3">Where your tracks live</h1>
              <AtmosphereExplainer />
            </>
          ) : null}

          {step === STEP.PROFILE ? <ProfileStep ref={profileRef} /> : null}

          {step === STEP.PERSONAS ? (
            <>
              <h1 className="mt-h">What do you want to track?</h1>
              <p className="mt-copy mt-dim mt-mt-2">
                Pick any that fit. Each one suggests a few tracks; you can drop them, edit them, or add your own
                later.
              </p>
              <Section>
                <PersonaGrid selected={selected} onToggle={togglePersona} />
              </Section>
              <Section label="Not sure yet">
                <Group>
                  <Row>
                    <span className="mt-row-k">Essentials</span>
                    <Words
                      value={essentials ? 'yes' : 'no'}
                      onChange={(v) => setEssentials(v === 'yes')}
                      options={YESNO}
                      ariaLabel="Start with a few essentials"
                    />
                    <span className="mt-row-t">Sleep · water · mood</span>
                  </Row>
                </Group>
              </Section>
            </>
          ) : null}

          {step === STEP.REVIEW ? (
            <>
              <h1 className="mt-h">Your first tracks</h1>
              <p className="mt-copy mt-dim mt-mt-2">
                {hasSelection
                  ? `${enabledCount} of ${groupIds.length} picked. Keep the ones you want, and turn any group into a folder.`
                  : 'Nothing picked yet.'}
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
                <p className="mt-copy mt-dim mt-mt-3">
                  Go back and pick what you do to see suggestions, or carry on and make your first track
                  yourself.
                </p>
              )}
            </>
          ) : null}

          {step === STEP.DONE ? (
            <>
              <h1 className="mt-h">You are all set</h1>
              <p className="mt-copy mt-dim mt-mt-3">
                {added.presets.length > 0
                  ? `Here is what is waiting for you${
                      added.folders.length === 1
                        ? ', in one folder'
                        : added.folders.length
                          ? `, in ${added.folders.length} folders`
                          : ''
                    }. Tap a track to log the first entry.`
                  : 'No tracks yet. Make one whenever you like — the + Track word is on the Tracks screen.'}
              </p>
              {added.presets.length > 0 ? (
                <Section
                  label={added.presets.length === 1 ? '1 track' : `${added.presets.length} tracks`}
                  note={added.folders.length ? added.folders.join(' · ') : null}
                >
                  <Group>
                    {added.presets.map((p) => (
                      <Row
                        key={p.id}
                        // Geometry only: a track's name is not a key, so it
                        // takes the row and its mark sits beside it.
                        style={{ gridTemplateColumns: 'minmax(0, 1fr) 96px' }}
                      >
                        <span className="mt-col mt-grow">
                          <span className="mt-ellipsis">{p.name}</span>
                          {p.blurb ? <span className="mt-meta mt-dim mt-ellipsis">{p.blurb}</span> : null}
                        </span>
                        <MiniLane kind={shapeOf(p)} />
                      </Row>
                    ))}
                  </Group>
                </Section>
              ) : null}
            </>
          ) : null}
        </div>
      </main>

      {/* The foot is the dock's action row: the step's reading (or, on
          desktop, Back) at the left and the one ink action at the right. On a
          phone the PAGE ROW sits under it (§C.3): ‹ Back at the left once there
          is somewhere to go back to, Skip at the right on every step until the
          outro. */}
      <div className="mt-ob-foot">
        <div className="mt-ob-act">
          {/* Nothing to go back TO on the first step or the outro (the tracks
              are written), so those two carry the status line instead. */}
          {footNote ? (
            <span className="mt-meta mt-dim mt-ellipsis">{footNote}</span>
          ) : !isMobile ? (
            <Btn variant="text" onClick={back} disabled={savingProfile || seeding}>
              Back
            </Btn>
          ) : (
            <span />
          )}
          <Btn onClick={next} disabled={savingProfile || seeding}>
            {nextLabel}
          </Btn>
        </div>
        {isMobile && step < STEP.DONE ? (
          <div className="mt-ob-row">
            <PageRow
              left={
                step > STEP.WELCOME ? (
                  <button type="button" className="mt-s mt-dim" onClick={back} disabled={savingProfile || seeding}>
                    <span aria-hidden="true">{'‹\u00A0'}</span>Back
                  </button>
                ) : null
              }
              right={
                <Btn variant="text" onClick={close} ariaLabel="Skip setting up">
                  Skip
                </Btn>
              }
            />
          </div>
        ) : null}
      </div>
    </div>
  )
}
