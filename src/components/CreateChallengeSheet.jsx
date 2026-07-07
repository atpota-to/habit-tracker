import { useState, useEffect, useMemo } from 'react'
import { ChevronLeft } from 'lucide-react'
import Sheet from './Sheet.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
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
import { isChallengeEligible, substrateOf, substrateStyle, SUBSTRATE_META } from '../constants/kinds.js'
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
      setDraft({ substrate: v.substrate, inputMethod: v.template?.inputMethod || null, config: {} })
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
      const created = await createChallenge(fields)
      if (invited.length && session?.did) {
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
  const canAdvance = isPickTracker ? !!sourceUri : isConfig ? datasetOk : true
  const canSubmit = !!name.trim() && !!substrate && (substrate !== 'dataset' || (metric.fields || []).length > 0)

  const back = () => {
    if (mode === 'edit') return onClose()
    if (step > 1) return setStep((s) => s - 1)
    setMode('choose')
  }

  const footer =
    mode === 'choose' ? (
      <button className="btn btn-ghost grow" onClick={onClose}>
        Cancel
      </button>
    ) : (
      <>
        <button className="btn btn-ghost" onClick={back} disabled={submitting}>
          <ChevronLeft size={16} /> {mode === 'edit' || step === 1 ? 'Cancel' : 'Back'}
        </button>
        {isMeta ? (
          <button className="btn btn-primary grow" onClick={submit} disabled={!canSubmit || submitting}>
            {submitting ? 'Saving…' : editing ? 'Save' : 'Create challenge'}
          </button>
        ) : (
          <button className="btn btn-primary grow" onClick={() => setStep((s) => Math.min(lastStep, s + 1))} disabled={!canAdvance}>
            Next
          </button>
        )}
      </>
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
    <div className="stack gap-16">
      <div className="field">
        <label>Name</label>
        <input className="input" value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. October running challenge" autoFocus={!isTouchDevice()} />
      </div>
      <div className="field">
        <label>Icon</label>
        <EmojiPicker value={icon} onChange={setIcon} kind={substrate || 'number'} />
      </div>
      <div className="field">
        <label>Description</label>
        <textarea className="textarea" value={description} onChange={(e) => setDescription(e.target.value)} placeholder="What's the challenge? Any rules?" />
      </div>
      <div className="row gap-16">
        <div className="field grow">
          <label>Starts</label>
          <input className="input" type="date" value={startDate} onChange={(e) => setStartDate(e.target.value)} />
        </div>
        <div className="field grow">
          <label>Ends</label>
          <input className="input" type="date" value={endDate} onChange={(e) => setEndDate(e.target.value)} />
        </div>
      </div>
      <div className="field">
        <label>Invite people (allowlist)</label>
        <HandleTypeahead selected={invited} onChange={setInvited} />
        <p className="tiny muted">
          Only listed people are scored on the leaderboard; leave empty to let anyone join. The list is advisory: AT
          Protocol records are world-readable, so the AppView enforces it, not privacy.
        </p>
      </div>
    </div>
  )

  const title = editing ? 'Edit challenge' : mode === 'choose' ? 'New challenge' : SUBSTRATE_META[substrate]?.label ? `New ${SUBSTRATE_META[substrate].label.toLowerCase()} challenge` : 'New challenge'

  return (
    <Sheet open={open} onClose={onClose} title={title} footer={footer} scrollResetKey={step}>
      <div className="stack gap-16" style={substrate ? substrateStyle(substrate) : undefined}>
        {mode === 'choose' && (
          <div className="stack gap-16">
            <p className="muted" style={{ margin: 0 }}>How do you want to set it up?</p>
            <button className="ch-entry" onClick={() => setMode(eligible.length ? 'tracker' : 'scratch')} disabled={!eligible.length} type="button">
              <div className="ch-entry-title">From one of my trackers</div>
              <div className="ch-entry-sub">{eligible.length ? 'Reuse a tracker’s setup and goal. Others can clone it in one tap.' : 'No eligible trackers yet. Build one from scratch.'}</div>
            </button>
            <button className="ch-entry" onClick={() => setMode('scratch')} type="button">
              <div className="ch-entry-title">From scratch</div>
              <div className="ch-entry-sub">Define the metric and goal for this challenge.</div>
            </button>
          </div>
        )}

        {isPickTracker && (
          <div className="field">
            <label>Pick a tracker to base the challenge on</label>
            <div className="folder-picklist">
              {eligible.map((t) => (
                <button key={t.uri} type="button" className="folder-pick" onClick={() => pickTracker(t)}>
                  <span className="folder-pick-glyph">
                    <TrackerGlyph icon={t.value?.icon} substrate={substrateOf(t)} size={16} />
                  </span>
                  <span className="grow truncate">{t.value?.name || 'Untitled'}</span>
                  <span className="tiny muted">{SUBSTRATE_META[substrateOf(t)]?.label}</span>
                </button>
              ))}
            </div>
          </div>
        )}

        {isPreset && <CreatePresetGrid onPick={pickPreset} />}

        {isConfig && (
          <div className="stack gap-16">
            {substrate === 'number' && <NumberInputConfig inputMethod={draft.inputMethod} config={draft.config} patch={patchConfig} />}
            {substrate === 'time' && <TimeInputConfig config={draft.config} patch={patchConfig} />}
            {substrate === 'list' && <ListInputConfig inputMethod={draft.inputMethod} config={draft.config} patch={patchConfig} />}
            {substrate === 'dataset' && (
              <>
                <div className="field">
                  <label>Fields</label>
                  <StructuredFieldBuilder fields={draft.config.fields || []} onChange={(f) => patchConfig({ fields: f })} />
                </div>
                <div className="field">
                  <label>Rollups (optional)</label>
                  <RollupEditor rollups={draft.config.rollups || []} fieldKeys={numericFieldKeys(draft.config.fields || [])} onChange={(r) => patchConfig({ rollups: r })} />
                </div>
              </>
            )}
            {substrate === 'project' && (
              <div className="field">
                <label>Milestones</label>
                <ProjectMilestoneBuilder milestones={draft.config.milestones || []} onChange={(m) => patchConfig({ milestones: m })} />
              </div>
            )}
          </div>
        )}

        {(isGoal || (mode === 'edit' && hasGoalStep)) && (
          <div className="stack gap-16">
            <p className="muted" style={{ margin: 0 }}>
              What’s the goal everyone competes on? <span className="tiny muted">(ranks the leaderboard)</span>
            </p>
            {goalPicker}
          </div>
        )}

        {isMeta && metaFields}

        {isMeta && (
          <div className="card stack" style={{ gap: 4 }}>
            <div className="tiny strong secondary">This challenge</div>
            <div className="small">
              {SUBSTRATE_META[substrate]?.label || 'Tracker'} · {rankDescriptor({ substrate, goal, template: { unit: metric.unit } })}
            </div>
          </div>
        )}
      </div>
    </Sheet>
  )
}
