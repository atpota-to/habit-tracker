import { useState, useEffect } from 'react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import HandleTypeahead from './HandleTypeahead.jsx'
import { useTrackers, createChallenge, updateChallenge } from '../state/trackerStore.js'
import { openBskyCompose } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { toStored, fromStored } from '../utils/scale.js'
import { resolveDidToHandle } from '../utils/didResolver.js'
import { isTouchDevice } from '../utils/device.js'

const dateToIso = (d) => (d ? new Date(`${d}T00:00:00`).toISOString() : undefined)
const isoToDate = (iso) => (iso ? String(iso).slice(0, 10) : '')
const plusDays = (n) => {
  const d = new Date()
  d.setDate(d.getDate() + n)
  return d.toISOString().slice(0, 10)
}

const RULES = [
  { value: 'mostTotal', label: 'Most total' },
  { value: 'mostDaysLogged', label: 'Most days' },
  { value: 'longestStreak', label: 'Longest streak' },
  { value: 'firstToTarget', label: 'First to target' },
]

export default function CreateChallengeSheet({ open, uri, onClose }) {
  const { challenges } = useTrackers()
  const { session } = useAuth()
  const editing = challenges.find((c) => c.uri === uri) || null

  const [name, setName] = useState('')
  const [description, setDescription] = useState('')
  const [icon, setIcon] = useState('')
  const [unit, setUnit] = useState('')
  const [kind, setKind] = useState('target')
  const [scale, setScale] = useState(0)
  const [rule, setRule] = useState('mostTotal')
  const [targetValue, setTargetValue] = useState('')
  const [startDate, setStartDate] = useState('')
  const [endDate, setEndDate] = useState('')
  const [invited, setInvited] = useState([])
  const [submitting, setSubmitting] = useState(false)

  useEffect(() => {
    if (!open) return
    const v = editing?.value
    setName(v?.name || '')
    setDescription(v?.description || '')
    setIcon(v?.icon || '')
    setUnit(v?.metric?.unit || '')
    setKind(v?.metric?.kind || 'target')
    setScale(v?.metric?.scale || 0)
    setRule(v?.rule || 'mostTotal')
    setTargetValue(v?.targetValue != null ? String(fromStored(v.targetValue, v?.metric?.scale || 0)) : '')
    setStartDate(isoToDate(v?.startDate) || plusDays(0))
    setEndDate(isoToDate(v?.endDate) || plusDays(30))
    setSubmitting(false)
    // Rehydrate the allowlist chips (DIDs → handles) when editing.
    setInvited([])
    const dids = v?.allowlist || []
    if (dids.length) {
      Promise.all(dids.map(async (did) => ({ did, handle: (await resolveDidToHandle(did)) || did }))).then(setInvited)
    }
  }, [open, uri])

  const numericKind = kind === 'target' || kind === 'average'

  const submit = async () => {
    if (!name.trim() || !unit.trim() || submitting) return
    setSubmitting(true)
    try {
      const s = numericKind ? Math.max(0, Math.min(6, Number(scale) || 0)) : 0
      const fields = {
        name: name.trim(),
        description: description.trim() || undefined,
        icon: icon || undefined,
        metric: { unit: unit.trim(), kind, scale: s },
        rule,
        startDate: dateToIso(startDate) || new Date().toISOString(),
        endDate: dateToIso(endDate) || dateToIso(plusDays(30)),
        visibility: 'public',
      }
      if (rule === 'firstToTarget' && targetValue !== '') fields.targetValue = toStored(Number(targetValue) || 0, s)
      if (invited.length) fields.allowlist = invited.map((a) => a.did)
      if (editing) {
        await updateChallenge(editing, fields)
        onClose()
      } else {
        const created = await createChallenge(fields)
        // Fresh challenge with invitees → offer to announce it on Bluesky right
        // away (@-mentioning them). This opening replaces this sheet.
        if (invited.length && session?.did) {
          const og = { kind: 'challenge', title: fields.name, subtitle: fields.description || `Compete on ${fields.metric?.unit || 'progress'}`, handle: session.handle }
          const link = shareUrl({ ...og, ref: session.handle || session.did, to: '/challenges' })
          openBskyCompose({
            kind: 'challenge',
            message: challengeInviteText({ challengeName: fields.name, unit: fields.metric?.unit, rule: fields.rule }),
            mentions: invited.filter((a) => a.handle).map((a) => ({ did: a.did, handle: a.handle })),
            embed: challengeCardEmbed({ link, challengeName: fields.name, description: fields.description }),
            link,
            ogImageUrl: ogImageUrl(og),
          })
        } else {
          onClose()
        }
      }
    } catch {
      /* store surfaces a toast */
    } finally {
      setSubmitting(false)
    }
  }

  const footer = (
    <>
      <button className="btn btn-ghost grow" onClick={onClose} disabled={submitting}>
        Cancel
      </button>
      <button className="btn btn-primary grow" onClick={submit} disabled={!name.trim() || !unit.trim() || submitting}>
        {submitting ? 'Saving…' : editing ? 'Save' : 'Create challenge'}
      </button>
    </>
  )

  return (
    <Sheet open={open} onClose={onClose} title={editing ? 'Edit challenge' : 'New challenge'} footer={footer}>
      <div className="stack gap-16">
        <div className="field">
          <label>Name</label>
          <input className="input" value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. October running challenge" autoFocus={!isTouchDevice()} />
        </div>

        <div className="field">
          <label>Icon</label>
          <EmojiPicker value={icon} onChange={setIcon} kind="target" />
        </div>

        <div className="field">
          <label>Description</label>
          <textarea className="textarea" value={description} onChange={(e) => setDescription(e.target.value)} placeholder="What's the challenge? Any rules?" />
        </div>

        <div className="row gap-16">
          <div className="field grow">
            <label>What's tracked</label>
            <Segmented
              value={kind}
              onChange={setKind}
              options={[
                { value: 'habit', label: 'Habit' },
                { value: 'target', label: 'Number' },
                { value: 'average', label: 'Average' },
              ]}
            />
          </div>
        </div>
        <div className="row gap-16">
          <div className="field grow">
            <label>Unit</label>
            <input className="input" value={unit} onChange={(e) => setUnit(e.target.value)} placeholder="km, min, pages, days…" />
          </div>
          {numericKind && (
            <div className="field grow">
              <label>Decimals</label>
              <input className="input tnum" type="number" min="0" max="6" value={scale} onChange={(e) => setScale(e.target.value)} />
            </div>
          )}
        </div>

        <div className="field">
          <label>Winner is</label>
          <Segmented value={rule} onChange={setRule} options={RULES} />
        </div>
        {rule === 'firstToTarget' && (
          <div className="field">
            <label>Target value</label>
            <input className="input tnum" type="number" inputMode="decimal" value={targetValue} onChange={(e) => setTargetValue(e.target.value)} placeholder={`e.g. 100 ${unit || ''}`} />
          </div>
        )}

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
            Only listed people are scored on the leaderboard. Leave empty to let anyone join. Note: this is advisory — AT Protocol records
            are world-readable, so the allowlist is enforced by the AppView, not privacy.
          </p>
        </div>
      </div>
    </Sheet>
  )
}
