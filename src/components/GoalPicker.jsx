import { useState } from 'react'
import GoalParamsForm from './GoalParamsForm.jsx'
import GoalFieldBinding from './GoalFieldBinding.jsx'
import { cx } from './mt/cx.js'
import { goalsForInput } from '../constants/kinds.js'

/**
 * The goal kind, and the parameters of whichever kind is chosen.
 *
 * Two layouts, both normative:
 *   'words' — Settings-Goal.dc.html: the kinds are outlined word buttons in a
 *             wrapping row, the chosen one carrying a 2px ink line, with the
 *             parameters as rows underneath.
 *   'rows'  — New-3-Goal.dc.html: the kinds are stacked option rows with a
 *             sentence each, and the chosen one EXPANDS to hold its own
 *             parameters, outlined 2px.
 *
 * Only the kinds valid for this substrate + input are offered
 * (`goalsForInput`), "No goal" always among them: a track without a goal is an
 * open record, not an unfinished one. Fully controlled — `goal` is the `#goal`
 * object or null, `onChange(goal|null)`.
 *
 * @param {string} substrate @param {string} inputMethod
 * @param {number} [scale] @param {string} [unit]
 * @param {{min,max}|null} [rating]
 * @param {Array} [fields] @param {Array} [rollups]   dataset binding sources
 * @param {object|null} goal @param {Function} onChange
 * @param {'words'|'rows'} [layout='words']
 * @param {object|string} [tape]  the track's label, which tints the scrub fill
 */
const SHORT = { none: 'No goal', streak: 'Streak', reach: 'Reach', range: 'Range', limit: 'Limit' }
const LONG = {
  none: 'No goal',
  streak: 'Keep a streak',
  reach: 'Reach a total',
  range: 'Stay in a range',
  limit: 'Stay under a limit',
}
const BLURB = {
  none: 'Just a record',
  streak: 'Log it every day, or N days a week',
  reach: 'Add it up to a target',
  range: 'Between a low and a high',
  limit: 'At most a target',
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

export default function GoalPicker({
  substrate,
  inputMethod,
  scale = 0,
  unit = '',
  rating = null,
  fields = [],
  rollups = [],
  goal,
  onChange,
  layout = 'words',
  tape,
}) {
  const types = goalsForInput(substrate, inputMethod)
  const activeType = goal?.type || 'none'
  const [binding, setBinding] = useState(() => resolveBinding(goal, fields, rollups))

  if (substrate === 'project' || types.length === 0) return null

  const needsBinding = substrate === 'dataset' && activeType !== 'none' && activeType !== 'streak'
  const effScale = substrate === 'number' ? scale : needsBinding ? binding?.scale || 0 : 0
  const effUnit = substrate === 'number' ? unit : needsBinding ? binding?.unit || '' : ''
  // A rating input bounds its numeric goals to [min,max]: the seeds and the
  // typed figures both clamp there.
  const effBounds =
    substrate === 'number' &&
    inputMethod === 'rating' &&
    rating &&
    Number.isFinite(Number(rating.min)) &&
    Number.isFinite(Number(rating.max))
      ? { min: Number(rating.min), max: Number(rating.max) }
      : null
  const effBasis = needsBinding ? binding?.basis : undefined
  const effKey = needsBinding ? binding?.key : undefined

  const pick = (t) => {
    if (t === activeType) return
    if (t === 'none') {
      onChange(null)
      return
    }
    setBinding(null)
    onChange({ type: t })
  }

  const params =
    activeType === 'none' ? null : (
      <>
        {needsBinding ? (
          <GoalFieldBinding
            fields={fields}
            rollups={rollups}
            goalType={activeType}
            value={binding ? { basis: binding.basis, key: binding.key } : null}
            onChange={setBinding}
          />
        ) : null}
        {!needsBinding || binding ? (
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
            layout={layout}
            tape={tape}
          />
        ) : null}
      </>
    )

  if (layout === 'rows') {
    return (
      <div className="mt-goalopts" role="radiogroup" aria-label="Goal">
        {types.map((t) => {
          const on = t === activeType
          return (
            <div key={t} className={cx('mt-goalopt', on && 'mt-goalopt--on')}>
              <button
                type="button"
                role="radio"
                aria-checked={on}
                className="mt-goalopt-b"
                onClick={() => pick(t)}
              >
                <span className="mt-goalopt-n">{LONG[t] || t}</span>
                <span className="mt-goalopt-s">{BLURB[t]}</span>
              </button>
              {on && params ? <div className="mt-goalopt-x">{params}</div> : null}
            </div>
          )
        })}
      </div>
    )
  }

  return (
    <>
      <div className="mt-caps--s mt-mb-1">Kind</div>
      <div className="mt-kinds" role="radiogroup" aria-label="Goal">
        {types.map((t) => {
          const on = t === activeType
          return (
            <button
              key={t}
              type="button"
              role="radio"
              aria-checked={on}
              className={cx('mt-kind', on && 'mt-kind--on')}
              onClick={() => pick(t)}
            >
              {SHORT[t] || t}
            </button>
          )
        })}
      </div>
      {params ? <div className="mt-mt-3">{params}</div> : null}
    </>
  )
}
