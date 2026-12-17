// A goal's date and checkpoints (D-30, P9.2; spec §6 "Pace toward a goal"):
// inside a reach that builds over time (a total in all, a count, a latest
// reading), By when (a date, optional), then a card per checkpoint (its
// figure in the goal's own unit, its date while By when is set, a name),
// each with Remove (and Undo), then Add a checkpoint, at most 12. Every edit
// goes through the goal form (`gf.set`), which stores them ordered on the way
// to the target, drops a checkpoint's date when the goal has none, and keeps
// the plan's start (`startDate`) once the first of them is set. A checkpoint
// at or past the goal, or dated after By when, is marked here and stops Save
// (trackerForm.js#createBlocker).
import { useId, useRef } from 'react'
import { Button, Field, FieldLabel, FieldMessages, Icons, Stepper } from '../../../ui'
import { pushToast } from '../../../state/toastStore.js'
import { useStableRowIds } from '../../../hooks/useStableRowIds.js'
import { CHECKPOINT_NAME_MAX, checkpointIssues, nextCheckpoint } from '../../../utils/goalForm.js'
import { MAX_CHECKPOINTS, dayText } from '../../../utils/goalPace.js'
import s from './Form.module.css'

const NAME_EXAMPLES = ['Halfway', 'Three quarters', 'The last stretch']

function Checkpoint({ row, index, look, figure, dated, issue, target, deadline, onChange, onRemove }) {
  const headId = useId()
  const errorId = useId()
  const n = index + 1
  const title = String(row.name || '').trim() || `Checkpoint ${n}`
  const error =
    issue === 'past'
      ? `Make it ${look.down ? 'more' : 'less'} than ${figure(target)}.`
      : issue === 'late'
        ? `Make it on or before ${dayText(deadline)}.`
        : ''
  return (
    <li>
      <div className={`${s.item} ${s.onCard}`} role="group" aria-labelledby={headId} aria-describedby={issue === 'past' ? errorId : undefined}>
        <div className={s.itemHead}>
          <h3 id={headId} className={s.itemTitle}>
            {title}
          </h3>
          <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={onRemove} aria-label={`Remove ${title}`}>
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
            unit={look.unit}
            format={look.format}
            lessLabel={look.lessLabel}
            moreLabel={look.moreLabel}
            onChange={(v) => onChange({ value: String(v) })}
          />
        </div>
        {issue === 'past' && <FieldMessages error={error} errorId={errorId} />}
        {dated && (
          <Field
            label="Date"
            note="optional"
            type="date"
            value={row.date || ''}
            max={deadline || undefined}
            error={issue === 'late' ? error : undefined}
            onChange={(e) => onChange({ date: e.target.value })}
          />
        )}
        <Field
          label="Name"
          note="optional"
          value={row.name || ''}
          maxLength={CHECKPOINT_NAME_MAX}
          placeholder={NAME_EXAMPLES[Math.min(index, NAME_EXAMPLES.length - 1)]}
          autoComplete="off"
          onChange={(e) => onChange({ name: e.target.value })}
        />
      </div>
    </li>
  )
}

/**
 * @param {{ gf: object, ctx: object, look: { step, decimals?, format, unit?, lessLabel, moreLabel, min?, max?, down? },
 *   figure: (v: number) => string }} props
 *   `gf` the goal form (hooks/useGoalForm.js); `look` the goal amount's
 *   stepper, which each checkpoint's shares; `figure` a figure with its unit
 *   ("24 books", "75 kg") for the marks
 */
export default function GoalPlanFields({ gf, ctx, look, figure }) {
  const { form, set } = gf
  const list = form.checkpoints || []
  const rows = useStableRowIds(list)
  const latest = useRef(form)
  latest.current = form
  const boxRef = useRef(null)
  const headId = useId()
  const deadline = form.deadline || ''
  const issues = checkpointIssues(form, ctx)
  const target = Number(form.targetValue) || 0
  // The plan starts the first time it gets a date or a checkpoint (D-30 §2).
  const start = () => form.startDate || new Date().toISOString()

  const setDeadline = (day) => {
    // Clearing the date drops the checkpoints' dates with it.
    if (!day) set({ deadline: '', checkpoints: list.map((c) => (c.date ? { ...c, date: '' } : c)) })
    else set({ deadline: day, startDate: start() })
  }
  const edit = (i, patch) => set({ checkpoints: list.map((c, j) => (j === i ? { ...c, ...patch } : c)) })
  const add = () => {
    if (list.length >= MAX_CHECKPOINTS) return
    rows.onAdd()
    set({ checkpoints: [...list, nextCheckpoint(form, ctx, { decimals: look.decimals ?? 0 })], startDate: start() })
    requestAnimationFrame(() => {
      const cards = boxRef.current?.querySelectorAll('ol > li') || []
      cards[cards.length - 1]?.querySelector('input')?.focus()
    })
  }
  const remove = (i) => {
    const removed = list[i]
    if (!removed) return
    rows.onRemove(i)
    set({ checkpoints: list.filter((_, j) => j !== i) })
    const name = String(removed.name || '').trim() || `Checkpoint ${i + 1}`
    pushToast(`Removed ${name}`, 'info', 6000, {
      label: 'Undo',
      onAction: () => {
        const cur = latest.current.checkpoints || []
        if (cur.length >= MAX_CHECKPOINTS) return
        const at = Math.min(i, cur.length)
        rows.onAdd()
        rows.onMove(cur.length, at)
        gf.set({ checkpoints: [...cur.slice(0, at), removed, ...cur.slice(at)] })
      },
    })
  }

  return (
    <>
      <Field label="By when" note="optional" type="date" value={deadline} onChange={(e) => setDeadline(e.target.value)} />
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
                dated={!!deadline}
                issue={issues[i]}
                target={target}
                deadline={deadline}
                onChange={(p) => edit(i, p)}
                onRemove={() => remove(i)}
              />
            ))}
          </ol>
        )}
        {list.length < MAX_CHECKPOINTS ? (
          <div>
            <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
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
