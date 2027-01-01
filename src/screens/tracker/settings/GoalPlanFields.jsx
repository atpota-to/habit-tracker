// A goal's plan (D-30, P9.2; spec §6 "Pace toward a goal"): inside a reach
// that builds over time (a total in all, a time tracker's hours in all, a
// count, a latest reading), what a total or a count counts (Everything, or
// From a date), By when (a date, optional), then a card per checkpoint (its
// figure in the goal's own unit, a time tracker's in hours, a date and a
// name, both optional), each with Remove (and Undo), then Add a checkpoint,
// at most 12. A checkpoint can be dated without By when: the pace then runs
// to it. Every edit goes through the goal form (`gf.set`), which stores
// them ordered on the way to the target and keeps the plan's start
// (`startDate`): stamped today when a goal that had no plan gets its first
// date or checkpoint, or the day it counts from. A checkpoint at or past
// the goal, dated after By when or before the plan's start, or not past one
// dated before it, is marked here and stops Save
// (trackerForm.js#createBlocker). `addOnOpen`, when given, adds one as the
// page opens (the tracker page's Add a checkpoint, `?add=checkpoint`), then
// is called, so the request is used once. Counts' third choice, This year
// (P9.4, goalForm.countsPatch), is the goal counting from 1 January to
// reach by 31 December, with no date to pick: From and By when are then
// not shown (the goal's own line says both), and its checkpoints are dated
// inside the year.
import { useEffect, useId, useRef } from 'react'
import { Button, Field, FieldLabel, FieldMessages, Icons, Segmented, Stepper } from '../../../ui'
import { dismissToast, pushToast } from '../../../state/toastStore.js'
import { useStableRowIds } from '../../../hooks/useStableRowIds.js'
import { CHECKPOINT_NAME_MAX, checkpointIssues, countsPatch, formCanCountFrom, formCounts, formStartDay, nextCheckpoint } from '../../../utils/goalForm.js'
import { MAX_CHECKPOINTS, dayText } from '../../../utils/goalPace.js'
import { dayKey } from '../../../utils/dates.js'
import s from './Form.module.css'

const COUNTS = [
  { value: 'all', label: 'Everything' },
  { value: 'year', label: 'This year' },
  { value: 'start', label: 'From a date' },
]

// A name to suggest by how far along the way a checkpoint is.
function nameExample(value, { from, target }, used) {
  const span = target - from
  if (!span) return ''
  const share = (Number(value) - from) / span
  const pick = share >= 0.85 ? 'The last stretch' : share >= 0.65 ? 'Three quarters' : share >= 0.4 && share <= 0.6 ? 'Halfway' : ''
  return pick && !used.has(pick.toLowerCase()) ? pick : ''
}

function Checkpoint({ row, index, look, figure, mark, minDay, deadline, example, onChange, onRemove }) {
  const headId = useId()
  const errorId = useId()
  const n = index + 1
  const title = String(row.name || '').trim() || `Checkpoint ${n}`
  const { issue, prior } = mark || {}
  const more = look.down ? 'less' : 'more'
  const amountError =
    issue === 'past'
      ? `Make it ${look.down ? 'more' : 'less'} than ${figure(look.target)}.`
      : issue === 'order'
        ? `Make it ${more} than ${figure(prior)}, the checkpoint dated before it.`
        : ''
  const dateError = issue === 'late' ? `Make it on or before ${dayText(deadline)}.` : issue === 'early' ? `Make it on or after ${dayText(minDay)}.` : ''
  return (
    <li>
      <div className={`${s.item} ${s.onCard}`} role="group" aria-labelledby={headId} aria-describedby={amountError ? errorId : undefined}>
        <div className={s.itemHead}>
          <h3 id={headId} className={s.itemTitle}>
            {title}
          </h3>
          <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={onRemove} aria-label={`Remove ${title}`} data-remove>
            Remove
          </Button>
        </div>
        <div className={s.stepperRow}>
          <Stepper
            label={`${title}, the amount`}
            value={Number(row.value) || 0}
            step={look.step}
            decimals={look.decimals}
            min={look.min}
            max={look.max}
            unit={look.unitOf(Number(row.value) || 0)}
            format={look.format}
            lessLabel={look.lessLabel}
            moreLabel={look.moreLabel}
            onChange={(v) => onChange({ value: String(v) })}
          />
        </div>
        {amountError && <FieldMessages error={amountError} errorId={errorId} />}
        <Field
          label="Date"
          note="optional"
          type="date"
          value={row.date || ''}
          min={minDay || undefined}
          max={deadline || undefined}
          error={dateError || undefined}
          onChange={(e) => onChange({ date: e.target.value })}
        />
        <Field
          label="Name"
          note="optional"
          value={row.name || ''}
          maxLength={CHECKPOINT_NAME_MAX}
          placeholder={example || undefined}
          autoComplete="off"
          onChange={(e) => onChange({ name: e.target.value })}
        />
      </div>
    </li>
  )
}

/**
 * @param {{ gf: object, ctx: object, look: { step, decimals?, format, unit?, lessLabel, moreLabel, min?, max?, down?, target },
 *   figure: (v: number) => string, current?: number|null, addOnOpen?: (() => void)|null }} props
 *   `gf` the goal form (hooks/useGoalForm.js); `look` the goal amount's
 *   stepper, which each checkpoint's shares, and its target in the
 *   stepper's figures; `figure` a figure with its unit ("24 books", "75 kg")
 *   for the marks; `current` where the goal stands now, in the form's
 *   figures (a new checkpoint starts from it)
 */
export default function GoalPlanFields({ gf, ctx, look, figure, current = null, addOnOpen = null }) {
  const { form, set } = gf
  const list = form.checkpoints || []
  const rows = useStableRowIds(list)
  const latest = useRef(form)
  latest.current = form
  const boxRef = useRef(null)
  const addRef = useRef(null)
  const undoToast = useRef(null)
  const headId = useId()
  const countsId = useId()
  const today = dayKey()
  const deadline = form.deadline || ''
  const marks = checkpointIssues(form, ctx, { detail: true })
  const minDay = formStartDay(form)
  const countable = formCanCountFrom(form, ctx)
  const counts = formCounts(form, ctx)
  const yearly = counts === 'year'
  // The plan starts the first time a goal with none gets a date or a
  // checkpoint (D-30 §2); a goal that had one keeps its start.
  const start = () => latest.current.startDate || (latest.current.planned ? '' : today)
  const used = new Set(list.map((c) => String(c.name || '').trim().toLowerCase()).filter(Boolean))
  const from = current != null && Number.isFinite(Number(current)) ? Number(current) : look.down ? look.target * 1.1 : 0

  // The Undo of a removed checkpoint goes with the form it would put it back in.
  useEffect(() => () => undoToast.current != null && dismissToast(undoToast.current), [])

  const setDeadline = (day) => {
    // Clearing the date leaves the checkpoints' dates as they are.
    if (!day) set({ deadline: '' })
    else set({ deadline: day, startDate: start() })
  }
  const setCounts = (v) => set(countsPatch(latest.current, v))
  const edit = (i, patch) => {
    const cur = latest.current.checkpoints || []
    set({ checkpoints: cur.map((c, j) => (j === i ? { ...c, ...patch } : c)), ...(patch.date ? { startDate: start() } : {}) })
  }
  const add = () => {
    const cur = latest.current.checkpoints || []
    if (cur.length >= MAX_CHECKPOINTS) return
    rows.onAdd()
    set({ checkpoints: [...cur, nextCheckpoint(latest.current, ctx, { decimals: look.decimals ?? 0, current })], startDate: start() })
    requestAnimationFrame(() => {
      const cards = boxRef.current?.querySelectorAll('ol > li') || []
      const card = cards[cards.length - 1]
      card?.scrollIntoView?.({ block: 'nearest' })
      card?.querySelector('input')?.focus()
    })
  }
  // Focus the Remove of the card now at `i`, else the one before it, else Add.
  const focusAfterRemove = (i) =>
    requestAnimationFrame(() => {
      const cards = boxRef.current?.querySelectorAll('ol > li') || []
      const btn = (cards[i] || cards[i - 1])?.querySelector('button[data-remove]')
      if (btn) btn.focus()
      else addRef.current?.focus()
    })
  const remove = (i) => {
    const removed = list[i]
    if (!removed) return
    rows.onRemove(i)
    set({ checkpoints: list.filter((_, j) => j !== i) })
    focusAfterRemove(i)
    const name = String(removed.name || '').trim() || `Checkpoint ${i + 1}`
    if (undoToast.current != null) dismissToast(undoToast.current)
    undoToast.current = pushToast(`Removed ${name}`, 'info', 6000, {
      label: 'Undo',
      onAction: () => {
        undoToast.current = null
        const cur = latest.current.checkpoints || []
        if (cur.length >= MAX_CHECKPOINTS) return
        const at = Math.min(i, cur.length)
        rows.onAdd()
        rows.onMove(cur.length, at)
        gf.set({ checkpoints: [...cur.slice(0, at), removed, ...cur.slice(at)] })
        requestAnimationFrame(() => boxRef.current?.querySelectorAll('ol > li')[at]?.querySelector('input')?.focus())
      },
    })
  }

  // The tracker page's Add a checkpoint opens here with one added, once the
  // form has read the goal (its first emit is the baseline, not an edit).
  // Marked inside the frame, so an effect run twice (StrictMode) still adds
  // one: the first run's frame is cancelled, the second's adds.
  const added = useRef(false)
  useEffect(() => {
    if (!addOnOpen) return
    const id = requestAnimationFrame(() => {
      if (added.current) return
      added.current = true
      add()
      addOnOpen()
    })
    return () => cancelAnimationFrame(id)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [addOnOpen])

  return (
    <>
      {countable && (
        <div className={s.group}>
          <FieldLabel id={countsId}>Counts</FieldLabel>
          <Segmented kind="radio" labelledBy={countsId} surface="sunken" value={counts} items={COUNTS} onChange={setCounts} />
          {counts === 'start' && <Field label="From" type="date" value={form.startDate || ''} max={today} onChange={(e) => e.target.value && set({ startDate: e.target.value })} />}
        </div>
      )}
      {!yearly && (
        <Field
          label="By when"
          note="optional"
          type="date"
          value={deadline}
          min={minDay || undefined}
          hint={deadline && deadline < today ? 'That date has gone by.' : undefined}
          onChange={(e) => setDeadline(e.target.value)}
        />
      )}
      <div className={s.group} ref={boxRef}>
        <FieldLabel id={headId} note="optional">
          Checkpoints
        </FieldLabel>
        {list.length > 0 && (
          <ol className={s.list} aria-labelledby={headId}>
            {list.map((c, i) => (
              <Checkpoint
                key={rows.ids[i]}
                row={c}
                index={i}
                look={look}
                figure={figure}
                mark={marks[i]}
                minDay={minDay}
                deadline={deadline}
                example={String(c.name || '').trim() ? '' : nameExample(c.value, { from, target: look.target }, used)}
                onChange={(p) => edit(i, p)}
                onRemove={() => remove(i)}
              />
            ))}
          </ol>
        )}
        {list.length < MAX_CHECKPOINTS ? (
          <div>
            <Button ref={addRef} variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
              Add a checkpoint
            </Button>
          </div>
        ) : (
          <p className={s.note}>That’s 12, the most a goal holds.</p>
        )}
      </div>
    </>
  )
}
