import { useState, useEffect, useMemo } from 'react'
import { ChevronLeft } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Glyph from './grain/Glyph.jsx'
import Field, { TextField } from './grain/Field.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import SpaceDestination from './SpaceDestination.jsx'
import CreatePresetGrid from './CreatePresetGrid.jsx'
import NumberInputConfig from './NumberInputConfig.jsx'
import TimeInputConfig from './TimeInputConfig.jsx'
import ListInputConfig from './ListInputConfig.jsx'
import StructuredFieldBuilder, { numericFieldKeys, serializeFields } from './StructuredFieldBuilder.jsx'
import RollupEditor, { serializeRollups } from './RollupEditor.jsx'
import ProjectMilestoneBuilder from './ProjectMilestoneBuilder.jsx'
import GoalPicker from './GoalPicker.jsx'
import { buildFields } from './CreateTrackerSheet.jsx'
import { useTrackers, createChallenge, updateChallenge } from '../state/trackerStore.js'
import { openBskyCompose } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { isChallengeEligible, substrateOf, SUBSTRATE_META } from '../constants/kinds.js'
import { rankDescriptor } from '../utils/challenge.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { resolveDidToHandle } from '../utils/didResolver.js'
import { isTouchDevice } from '../utils/device.js'

const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']
const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const isoToDate = (iso) => (iso ? String(iso).slice(0, 10) : '')
const plusDays = (n) => {
  const d = new Date()
  d.setDate(d.getDate() + n)
  return d.toISOString().slice(0, 10)
}

// The template subset (metric config a joiner clones) from a create draft, reusing
// the tracker serialization so a challenge and a real tracker never diverge.
function templateFromDraft(draft) {
  const rec = buildFields({ ...draft, name: draft.name || ' ', description: '', visibility: 'public' })
  const tpl = {}
  for (const k of ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']) {
    if (rec[k] !== undefined) tpl[k] = rec[k]
  }
  return tpl
}
// The same subset lifted off an existing tracker record.
function templateFromTracker(tracker) {
  const v = tracker?.value || {}
  const tpl = {}
  for (const k of ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']) {
    if (v[k] !== undefined) tpl[k] = v[k]
  }
  return tpl
}

export default function CreateChallengeSheet({ open, uri, onClose }) {
  const { challenges, trackers } = useTrackers()
  const { session } = useAuth()
  const editing = challenges.find((c) => c.uri === uri) || null

  // 'choose' (pick entry point) | 'tracker' | 'scratch' | 'edit'
  const [mode, setMode] = useState('choose')
  const [step, setStep] = useState(1)
  const [submitting, setSubmitting] = useState(false)

  // shared challenge meta
  const [name, setName] = useState('')
  const [description, setDescription] = useState('')
  const [icon, setIcon] = useState('')
  const [startDate, setStartDate] = useState('')
  const [endDate, setEndDate] = useState('')
  const [invited, setInvited] = useState([])
  // atproto Spaces: run the challenge inside a group space so only its members
  // can see the field. null = the public network, which stays the default.
  const [space, setSpace] = useState(null)
  const [goal, setGoal] = useState(null)

  // from-a-tracker source + from-scratch draft
  const [sourceUri, setSourceUri] = useState('')
  const [draft, setDraft] = useState({ substrate: null, inputMethod: null, config: {} })

  useEffect(() => {
    if (!open) return
    setSubmitting(false)
    if (editing) {
      const v = editing.value
      setMode('edit')
      setStep(1)
      setName(v.name || '')
      setDescription(v.description || '')
      setIcon(v.icon || '')
      setStartDate(isoToDate(v.startDate) || plusDays(0))
      setEndDate(isoToDate(v.endDate) || plusDays(30))
      setGoal(v.goal || null)
      // Seed the draft from the STORED TEMPLATE, not an empty object. Edit mode
      // reads its metric from `editing.value.template` and never renders the
      // config editors, so `{}` was invisible today — but it left `draft` lying
      // about the challenge, and anything that later reads `draft.config` here
      // (a field builder, a rollup editor, a validity check) would silently see
      // a dataset challenge with no columns.
      const t = v.template || {}
      setDraft({
        substrate: v.substrate,
        inputMethod: t.inputMethod || null,
        config: {
          scale: t.scale,
          unit: t.unit,
          rating: t.rating,
          fields: t.fields || [],
          rollups: t.rollups || [],
          milestones: t.milestones || [],
        },
      })
      setInvited([])
      const dids = v.allowlist || []
      if (dids.length) Promise.all(dids.map(async (d) => ({ did: d, handle: (await resolveDidToHandle(d)) || d }))).then(setInvited)
    } else {
      setMode('choose')
      setStep(1)
      setName('')
      setDescription('')
      setIcon('')
      setStartDate(plusDays(0))
      setEndDate(plusDays(30))
      setInvited([])
      setGoal(null)
      setSourceUri('')
      setDraft({ substrate: null, inputMethod: null, config: {} })
    }
  }, [open, uri])

  const sourceTracker = trackers.find((t) => t.uri === sourceUri) || null
  const eligible = trackers.filter((t) => !t.value?.archivedAt && isChallengeEligible(t))

  // The active metric (substrate + config) — from the picked tracker, the scratch
  // draft, or (when editing) the stored template. Drives GoalPicker + the template.
  const metric = useMemo(() => {
    if (mode === 'tracker' && sourceTracker) {
      const v = sourceTracker.value || {}
      return {
        substrate: substrateOf(sourceTracker),
        inputMethod: v.inputMethod || null,
        scale: Math.max(0, Math.min(6, Number(v.scale) || 0)),
        unit: v.unit || '',
        rating: v.rating || null,
        fields: v.fields || [],
        rollups: v.rollups || [],
      }
    }
    if (mode === 'edit' && editing) {
      const t = editing.value.template || {}
      return {
        substrate: editing.value.substrate,
        inputMethod: t.inputMethod || null,
        scale: Math.max(0, Math.min(6, Number(t.scale) || 0)),
        unit: t.unit || '',
        rating: t.rating || null,
        fields: t.fields || [],
        rollups: t.rollups || [],
      }
    }
    // scratch
    const cfg = draft.config || {}
    const fields = serializeFields(cfg.fields || [])
    return {
      substrate: draft.substrate,
      inputMethod: draft.inputMethod,
      scale: Math.max(0, Math.min(6, Number(cfg.scale) || 0)),
      unit: cfg.unit || '',
      rating: cfg.rating || null,
      fields,
      rollups: serializeRollups(cfg.rollups || [], fields.filter((f) => NUMERIC_FIELD_TYPES.includes(f.type)).map((f) => f.key)) || [],
    }
  }, [mode, sourceTracker, draft, editing])

  const substrate = metric.substrate
  const hasGoalStep = substrate && substrate !== 'project'

  const patchConfig = (p) => setDraft((d) => ({ ...d, config: { ...d.config, ...p } }))
  const pickPreset = (preset) => {
    setDraft({ substrate: preset.substrate, inputMethod: preset.inputMethod, config: { ...(preset.defaults || {}) } })
    setGoal(null)
    setStep(2)
  }
  const pickTracker = (t) => {
    setSourceUri(t.uri)
    if (!name.trim()) setName(t.value?.name || '')
    if (!icon) setIcon(t.value?.icon || '')
    setGoal(t.value?.goal || null)
    setStep(2)
  }

  // Steps per mode. scratch: 1 preset · 2 config · 3 goal(if any) · meta.
  // tracker: 1 pick · 2 goal(if any) · meta. edit: single form.
  const scratchLast = hasGoalStep ? 4 : 3
  const trackerLast = hasGoalStep ? 3 : 2

  const buildTemplate = () => {
    if (mode === 'tracker' && sourceTracker) return { icon: sourceTracker.value?.icon, ...templateFromTracker(sourceTracker) }
    if (mode === 'edit' && editing) return editing.value.template
    return templateFromDraft({ ...draft, icon })
  }

  const submit = async () => {
    if (!name.trim() || !substrate || submitting) return
    setSubmitting(true)
    try {
      const fields = {
        name: name.trim(),
        substrate,
        description: description.trim() || undefined,
        icon: icon || undefined,
        startDate: dateToIso(startDate) || new Date().toISOString(),
        endDate: dateToIso(endDate) || dateToIso(plusDays(30)),
        visibility: 'public',
      }
      if (goal && goal.type) fields.goal = goal
      if (invited.length) fields.allowlist = invited.map((a) => a.did)
      if (editing) {
        // Substrate + template are locked once created (participants may have cloned).
        await updateChallenge(editing, fields)
        onClose()
        return
      }
      fields.template = buildTemplate()
      const created = await createChallenge(fields, { space })
      if (invited.length && session?.did && !space) {
        const og = { kind: 'challenge', title: fields.name, subtitle: fields.description || rankDescriptor(fields), handle: session.handle }
        const link = shareUrl({ ...og, ref: session.handle || session.did, to: '/challenges' })
        openBskyCompose({
          kind: 'challenge',
          message: challengeInviteText({ challengeName: fields.name, unit: fields.template?.unit, goalType: fields.goal?.type }),
          mentions: invited.filter((a) => a.handle).map((a) => ({ did: a.did, handle: a.handle })),
          embed: challengeCardEmbed({ link, challengeName: fields.name, description: fields.description }),
          link,
          ogImageUrl: ogImageUrl(og),
        })
      } else {
        onClose()
      }
    } catch {
      /* store surfaces a toast */
    } finally {
      setSubmitting(false)
    }
  }

  // ---- derived flow flags ----
  const isMeta = (mode === 'scratch' && step === scratchLast) || (mode === 'tracker' && step === trackerLast) || mode === 'edit'
  const isGoal = hasGoalStep && ((mode === 'scratch' && step === 3) || (mode === 'tracker' && step === 2))
  const isConfig = mode === 'scratch' && step === 2
  const isPreset = mode === 'scratch' && step === 1
  const isPickTracker = mode === 'tracker' && step === 1
  const lastStep = mode === 'scratch' ? scratchLast : mode === 'tracker' ? trackerLast : 1
  const datasetOk = substrate !== 'dataset' || serializeFields(draft.config.fields || []).length > 0
  // The preset step gates like the tracker step: with nothing picked, Next led
  // to a blank config step and a Create button disabled forever with no reason.
  const canAdvance = isPickTracker ? !!sourceUri : isPreset ? !!draft.substrate : isConfig ? datasetOk : true
  // A dataset challenge needs columns before it can be CREATED — that is when the
  // template is written. Editing never resubmits the template (updateChallenge
  // merges, and substrate + template are locked once participants may have
  // cloned), so applying the rule to an edit disabled Save over a value that was
  // not being written: a challenge whose stored template had no columns could
  // never have its name, dates or goal corrected, with no message saying why.
  const needsColumns = !editing && substrate === 'dataset' && (metric.fields || []).length === 0
  const canSubmit = !!name.trim() && !!substrate && !needsColumns

  const back = () => {
    if (mode === 'edit') return onClose()
    if (step > 1) return setStep((s) => s - 1)
    setMode('choose')
  }

  const footer =
    mode === 'choose' ? // Nothing to go forward to yet — the two rows ARE the step, and the head's
    // close X is already the way out. A footer holding only Cancel spends the
    // thumb position reserved for the primary action on the escape hatch.
    null : (
      <div className="g-inline">
        {/* The label states what the press does: on step 1 `back()` returns to
            'choose' (the head's X and the scrim are the exits); only edit mode
            truly closes. */}
        <Btn size="lg" icon={<ChevronLeft size={16} />} onClick={back} disabled={submitting}>
          {mode === 'edit' ? 'Cancel' : 'Back'}
        </Btn>
        {isMeta ? (
          <Btn variant="primary" size="lg" className="g-grow" onClick={submit} disabled={!canSubmit || submitting}>
            {submitting ? 'Saving…' : editing ? 'Save' : 'Create challenge'}
          </Btn>
        ) : (
          <Btn variant="primary" size="lg" className="g-grow" onClick={() => setStep((s) => Math.min(lastStep, s + 1))} disabled={!canAdvance}>
            Next
          </Btn>
        )}
      </div>
    )

  const goalPicker = (
    <GoalPicker
      substrate={substrate}
      inputMethod={metric.inputMethod}
      scale={metric.scale}
      unit={metric.unit}
      rating={metric.rating}
      fields={metric.fields}
      rollups={metric.rollups}
      goal={goal}
      onChange={setGoal}
    />
  )

  const metaFields = (
    <div className="g-stack">
      <TextField
        label="Name"
        value={name}
        onChange={setName}
        placeholder="e.g. October running challenge"
        autoFocus={!isTouchDevice()}
      />
      <Field label="Icon">
        <EmojiPicker value={icon} onChange={setIcon} kind={substrate || 'number'} suggestFrom={`${name} ${description}`} />
      </Field>
      <TextField
        label="Description"
        value={description}
        onChange={setDescription}
        multiline
        placeholder="What's the challenge? Any rules?"
      />
      <div className="g-cols">
        <TextField label="Starts" type="date" value={startDate} onChange={setStartDate} />
        <TextField label="Ends" type="date" value={endDate} onChange={setEndDate} />
      </div>
      {/* A group space is the only way this app can make a challenge genuinely
          member-only: membership is enforced by the space authority, which
          simply won't issue a credential to anyone else. Absent unless the PDS
          serves spaces and the user has a group to run it in. */}
      <SpaceDestination value={space} onChange={setSpace} label="Run it in" groupsOnly />
      <Field
        label="Invite people"
        hint={
          space
            ? 'Everyone in the group can already see this challenge. Naming people here just marks who’s ranked.'
            : 'Only invited people are ranked; leave it empty to let anyone join. Invites are advisory, not private — like everything on the AT Protocol, the list is publicly readable.'
        }
      >
        <HandleTypeahead selected={invited} onChange={setInvited} />
      </Field>
    </div>
  )

  const title = editing ? 'Edit challenge' : mode === 'choose' ? 'New challenge' : SUBSTRATE_META[substrate]?.label ? `New ${SUBSTRATE_META[substrate].label.toLowerCase()} challenge` : 'New challenge'

  return (
    <Sheet open={open} onClose={onClose} title={title} footer={footer} scrollResetKey={step}>
      {mode === 'choose' && (
        // One heading, not two: the question is the heading. A `.g-label`
        // "START FROM" sitting on top of it was the same doubled-heading noise
        // the create-tracker sheet had. The subs are short enough to fit the
        // row instead of being cut mid-word.
        <Section>
          <p className="g-lede g-mb-3">How do you want to set it up?</p>
          <Group>
            <Row
              onPress={() => setMode(eligible.length ? 'tracker' : 'scratch')}
              disabled={!eligible.length}
              label="From one of my trackers"
              sub={eligible.length ? 'Reuse a tracker’s setup and goal' : 'No eligible trackers yet'}
              chevron
            />
            <Row onPress={() => setMode('scratch')} label="From scratch" sub="Define the metric and goal here" chevron />
          </Group>
        </Section>
      )}

      {isPickTracker && (
        <Section label="From a tracker">
          <p className="g-lede g-mt-3">Pick the tracker the challenge is based on.</p>
          <Group>
            {eligible.map((t) => (
              <Row
                key={t.uri}
                onPress={() => pickTracker(t)}
                on={t.uri === sourceUri}
                icon={<Glyph icon={t.value?.icon} size={20} />}
                label={t.value?.name || 'Untitled'}
                value={SUBSTRATE_META[substrateOf(t)]?.label}
                tone="quiet"
                chevron
              />
            ))}
          </Group>
        </Section>
      )}

      {isPreset && (
        <CreatePresetGrid
          onPick={pickPreset}
          lede="How will people measure this? The six rows here are live — try one."
          moreLabel="More ways to measure"
        />
      )}

      {/* Every step opens the same way — a labelled Section — so the content's
          top edge doesn't jump between screens as you step through. */}
      {isConfig && (
        <Section label="The metric">
          <div className="g-stack">
            {substrate === 'number' && <NumberInputConfig inputMethod={draft.inputMethod} config={draft.config} patch={patchConfig} />}
            {substrate === 'time' && <TimeInputConfig config={draft.config} patch={patchConfig} />}
            {substrate === 'list' && <ListInputConfig inputMethod={draft.inputMethod} config={draft.config} patch={patchConfig} />}
            {substrate === 'dataset' && (
              <>
                <Field label="Fields">
                  <StructuredFieldBuilder fields={draft.config.fields || []} onChange={(f) => patchConfig({ fields: f })} />
                </Field>
                <Field label="Rollups (optional)">
                  <RollupEditor rollups={draft.config.rollups || []} fieldKeys={numericFieldKeys(draft.config.fields || [])} onChange={(r) => patchConfig({ rollups: r })} />
                </Field>
              </>
            )}
            {substrate === 'project' && (
              <Field label="Milestones">
                <ProjectMilestoneBuilder
                  milestones={draft.config.milestones || []}
                  onChange={(m) => patchConfig({ milestones: m })}
                  owner={{ space }}
                />
              </Field>
            )}
          </div>
        </Section>
      )}

      {(isGoal || (mode === 'edit' && hasGoalStep)) && (
        <Section label="Goal">
          {/* g-mt-3: a lede after a sec-head gets no margin of its own (only
              field/stack/cols do), so text sat flush on the head's hairline. */}
          <p className="g-lede g-mt-3">
            What’s the goal everyone competes on? It ranks the leaderboard — everyone who joins clones this exact
            metric.
          </p>
          <div className="g-mt-4">{goalPicker}</div>
        </Section>
      )}

      {isMeta && <Section label="Details">{metaFields}</Section>}

      {isMeta && (
        <Section label="This challenge">
          <Group>
            <Row label="Metric" value={SUBSTRATE_META[substrate]?.label || 'Tracker'} tone="quiet" />
            <Row label="Ranks by" value={rankDescriptor({ substrate, goal, template: { unit: metric.unit } })} tone="accent" />
          </Group>
        </Section>
      )}
    </Sheet>
  )
}
