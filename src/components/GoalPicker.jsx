import { useState } from 'react'
import GoalParamsForm from './GoalParamsForm.jsx'
import GoalFieldBinding from './GoalFieldBinding.jsx'
import { goalsForInput } from '../constants/kinds.js'

// Shared goal editor used by both the create sheet (Step 3) and tracker Settings
// (GoalSettings). Offers only the goal types valid for this substrate + input
// (goalsForInput), lets you clear back to "None" (open tracker), and composes the
// dataset field/rollup binding + the per-type params form. Fully controlled:
// `goal` is the current #goal object (or null); `onChange(goalObj | null)`.
const TYPE_LABEL = { none: 'None', streak: 'Streak', reach: 'Reach', range: 'Range', limit: 'Limit' }
const TYPE_BLURB = {
  none: 'Just capture — no objective',
  streak: 'Do it on schedule',
  reach: 'Hit a number',
  range: 'Stay between two bounds',
  limit: 'Stay under a cap',
}

function resolveBinding(goal, fields, rollups) {
  if (!goal?.basis) return null
  if (goal.basis === 'count') return { basis: 'count', key: null, scale: 0, unit: 'rows' }
  if (goal.basis === 'field') {
    const f = (fields || []).find((x) => x.key === goal.key)
    return { basis: 'field', key: goal.key, scale: f?.scale || 0, unit: f?.unit || '' }
  }
  if (goal.basis === 'rollup') return { basis: 'rollup', key: goal.key, scale: 0, unit: '' }
  return null
}

export default function GoalPicker({ substrate, inputMethod, scale = 0, unit = '', rating = null, fields = [], rollups = [], goal, onChange }) {
  const types = goalsForInput(substrate, inputMethod)
  const activeType = goal?.type || 'none'
  const [binding, setBinding] = useState(() => resolveBinding(goal, fields, rollups))

  if (substrate === 'project' || types.length === 0) return null

  const needsBinding = substrate === 'dataset' && activeType !== 'none' && activeType !== 'streak'
  const effScale = substrate === 'number' ? scale : needsBinding ? binding?.scale || 0 : 0
  const effUnit = substrate === 'number' ? unit : needsBinding ? binding?.unit || '' : ''
  // A rating input bounds its numeric goals to [min,max]; used to seed in-range
  // defaults and clamp the goal inputs (GoalParamsForm).
  const effBounds =
    substrate === 'number' && inputMethod === 'rating' && rating && Number.isFinite(Number(rating.min)) && Number.isFinite(Number(rating.max))
      ? { min: Number(rating.min), max: Number(rating.max) }
      : null
  const effBasis = needsBinding ? binding?.basis : undefined
  const effKey = needsBinding ? binding?.key : undefined

  const pickType = (t) => {
    if (t === 'none') {
      onChange(null)
      return
    }
    setBinding(null)
    onChange({ type: t })
  }

  return (
    <div className="stack" style={{ gap: 14 }}>
      <div className="goal-type-grid">
        {types.map((t) => (
          <button key={t} type="button" className={`goal-type${activeType === t ? ' selected' : ''}`} onClick={() => pickType(t)}>
            <span className="goal-type-name">{TYPE_LABEL[t] || t}</span>
            <span className="goal-type-blurb">{TYPE_BLURB[t]}</span>
          </button>
        ))}
      </div>

      {activeType !== 'none' && (
        <div className="stack" style={{ gap: 12 }}>
          {needsBinding && (
            <GoalFieldBinding
              fields={fields}
              rollups={rollups}
              goalType={activeType}
              value={binding ? { basis: binding.basis, key: binding.key } : null}
              onChange={setBinding}
            />
          )}
          {(!needsBinding || binding) && (
            <GoalParamsForm
              type={activeType}
              substrate={substrate}
              inputMethod={inputMethod}
              scale={effScale}
              unit={effUnit}
              bounds={effBounds}
              basis={effBasis}
              key={`${activeType}:${effBasis || ''}:${effKey || ''}`}
              bindKey={effKey}
              goal={goal}
              onChange={onChange}
            />
          )}
        </div>
      )}
    </div>
  )
}
