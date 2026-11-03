import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { fromStored, toStored } from '../utils/scale.js'
import {
  goalFormFrom,
  goalFromForm,
  goalFormSignature,
  goalTargetSpan,
  goalFormPace,
  goalFormDuration,
  reachAggFor,
  defaultAgg,
} from '../utils/goalForm.js'

/**
 * useGoalForm(ctx, goal, onChange) → the editable form for one goal kind.
 *
 * Every edit emits a COMPLETE `#goal` through `onChange`. The form
 * re-initialises (and emits at once, so picking a kind yields a whole goal)
 * when the kind, the dataset binding or the scale changes (or a measured
 * one's unit, D-24), never when `goal` itself changes, which would clobber
 * an edit with the parent's echo of it. A measured goal's figures are typed
 * in its owner's unit (`goalForm.goalContext`); a figure left as it was read
 * keeps its stored value (`goalForm.goalFromForm`'s `prev`).
 *
 *   form            the fields, as real-valued strings (`goalForm.goalFormFrom`)
 *   set(partial)    edit and emit
 *   setQuiet(p)     edit without emitting (a picker mid-drag; emit on release with `set`)
 *   span            the target picker's scaled `{ min, max }`, fixed per kind
 *   storedTarget    the target as a scaled value (what a picker shows)
 *   fromPicker(v)   a picker's scaled value → `{ targetValue }` for `set`
 *   aggs, defaultAgg, isCount, isTime
 *   pace            "That is 2.9 km a day." for a periodic sum, else ''
 *   durationWords   "That is 2h 15m." for a time target, else ''
 *
 * Salvaged from the legacy `components/GoalParamsForm.jsx`.
 *
 * @param {{ type, substrate, inputMethod, scale?, unit?, bounds?, basis?, bindKey? }} ctx
 *   (build it with `goalForm.goalContext`)
 * @param {object|null} goal  the goal as stored or as last emitted
 * @param {(goal: object) => void} onChange
 */
export function useGoalForm(ctx, goal, onChange) {
  const sig = goalFormSignature(ctx)
  const [form, setFormState] = useState(() => goalFormFrom(goal, ctx))
  const formRef = useRef(form)
  const latest = useRef({ ctx, goal, onChange })
  latest.current = { ctx, goal, onChange }

  const setForm = useCallback((f) => {
    formRef.current = f
    setFormState(f)
  }, [])

  useEffect(() => {
    const { ctx: c, goal: g, onChange: emit } = latest.current
    const f = goalFormFrom(g, c)
    setForm(f)
    // The goal it was read from: a measured figure left as read keeps its stored value.
    if (emit) emit(goalFromForm(f, c, g))
  }, [sig, setForm])

  const set = useCallback(
    (partial) => {
      const nf = { ...formRef.current, ...partial }
      setForm(nf)
      const { ctx: c, goal: g, onChange: emit } = latest.current
      if (emit) emit(goalFromForm(nf, c, g))
    },
    [setForm],
  )

  const setQuiet = useCallback((partial) => setForm({ ...formRef.current, ...partial }), [setForm])

  // Fixed when the kind loads: recomputing it from the live value would move
  // the scale under the finger mid-drag. It is computed from the form the
  // kind starts with (`goalFormFrom`, as the effect below re-initialises
  // it), never from `form`, which still holds the previous kind's figures
  // during the render the kind changes in (the legacy picker remounted the
  // form per kind, so its span always came from the fresh form).
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const span = useMemo(() => goalTargetSpan(goalFormFrom(goal, ctx), ctx), [sig])

  const isCount = ctx.basis === 'count' || ctx.substrate === 'list' || ctx.substrate === 'game'
  const isTime = ctx.substrate === 'time'
  const sc = isCount ? 0 : ctx.scale || 0
  const storedTarget = isCount ? Math.floor(Number(form.targetValue) || 0) : toStored(Number(form.targetValue) || 0, ctx.scale || 0)
  const fromPicker = useCallback((v) => ({ targetValue: String(fromStored(v, sc)) }), [sc])

  return {
    form,
    set,
    setQuiet,
    span,
    storedTarget,
    fromPicker,
    aggs: reachAggFor(ctx.substrate, ctx.inputMethod),
    defaultAgg: defaultAgg(ctx.substrate, ctx.inputMethod, ctx.bounds || null),
    isCount,
    isTime,
    pace: goalFormPace(form, ctx),
    durationWords: goalFormDuration(form),
  }
}

export default useGoalForm
