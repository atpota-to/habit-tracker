// The log sheet's inputs, one per kind of tracker (D4b; spec §10.3 for the
// kinds the artboards don't draw). Each is controlled: the sheet
// (LogSheet.jsx) holds the state and writes through the store.
import { useId, useRef, useState } from 'react'
import {
  AmountInput,
  Button,
  Checkbox,
  CountInput,
  Field,
  FieldLabel,
  IconButton,
  Icons,
  PickGroup,
  RatingInput,
  Select,
  YesNoInput,
} from '../../ui'
import { ratingOptions, SELECT_AT } from '../../utils/dataset.js'
import { isMovingField, orderedColumns, sportOf } from '../../utils/workout.js'
import { paceFor } from '../../utils/kept.js'
import { fmtShort } from '../../utils/readings.js'
import { fmtMin, parseMin, spanMinutes, crossesMidnight, categoryOptions } from '../../utils/timeEntry.js'
import { formatDurationPadded } from '../../utils/duration.js'
import { resultModeOf } from '../../utils/game.js'
import { NOT_A_SCORE } from '../../utils/gameScorecard.js'
import { figureUnit } from '../../utils/figures.js'
import s from './LogSheet.module.css'

const decimalsOf = (step) => {
  const t = String(step)
  return t.includes('e-') ? Number(t.split('e-')[1]) : (t.split('.')[1] || '').length
}

export function AmountBody({ tracker, plan, value, onChange, color, inputRef }) {
  const unit = plan.unit
  // A measured amount keeps its unit's places (km: 2), more than its step's.
  const d = plan.decimals ?? decimalsOf(plan.step)
  return (
    <div className={s.tight}>
      <AmountInput
        ref={inputRef}
        value={value}
        onChange={onChange}
        step={plan.step}
        {...(plan.decimals != null ? { decimals: plan.decimals } : {})}
        min={plan.min}
        max={plan.max}
        unit={unit}
        label={unit ? `${tracker.value?.name || 'Amount'} in ${unit}` : tracker.value?.name || 'Amount'}
        picks={plan.picks}
        surface="page"
        color={color}
        showLog={false}
        format={(v) => Number(v).toFixed(d)}
      />
      {plan.hint && <p className={s.hint}>{plan.hint}</p>}
    </div>
  )
}

export function CountBody({ tracker, plan, value, onChange, color, inputRef }) {
  const pace = paceFor(tracker)
  const target = pace ? fmtShort(pace, plan.scale) : null
  return (
    <div className={s.tight}>
      <CountInput
        ref={inputRef}
        value={value}
        onChange={onChange}
        min={plan.min}
        max={plan.max}
        step={plan.step}
        // "of 8 glasses" under the number, as the head says "5 of 8 glasses".
        unit={target ? undefined : plan.unit || undefined}
        target={target ? `of ${target}${plan.unit ? ` ${plan.unit}` : ''}` : undefined}
        label={`${tracker.value?.name || 'Count'}${plan.unit ? `, ${plan.unit}` : ''} for the day`}
        picks={plan.picks}
        surface="page"
        color={color}
      />
      {plan.hint && <p className={s.hint}>{plan.hint}</p>}
    </div>
  )
}

/** A rating's answers from the tracker's range and words (1 to 5, Awful to Great by default). */
export function ratingChoices(tracker) {
  const r = tracker.value?.rating || {}
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
  const labels = Array.isArray(r.labels) ? r.labels : []
  const out = []
  for (let n = min; n <= max && out.length < 11; n++) out.push({ value: n, label: labels[n - min] || String(n) })
  return out
}

export function RatingBody({ tracker, value, onChange, hint, inputRef }) {
  const options = ratingChoices(tracker)
  return (
    <div className={s.tight}>
      {options.length <= 7 ? (
        <RatingInput ref={inputRef} options={options} value={value} onChange={onChange} label={`How was ${tracker.value?.name || 'it'}?`} surface="page" layout="phone" digitKeys />
      ) : (
        <PickGroup label={`How was ${tracker.value?.name || 'it'}?`} value={value} onChange={onChange} options={options} columns={Math.min(options.length, 6)} />
      )}
      {hint && <p className={s.hint}>{hint}</p>}
    </div>
  )
}

export function YesNoBody({ tracker, value, onChange, hint, inputRef }) {
  return (
    <div className={s.tight}>
      <YesNoInput
        ref={inputRef}
        value={value == null ? null : value ? 'yes' : 'no'}
        onYes={() => onChange(true)}
        onNo={() => onChange(false)}
        yesLabel="Done"
        noLabel="Not done"
        label={`Did you do ${tracker.value?.name || 'it'}?`}
        surface="page"
        layout="phone"
      />
      {hint && <p className={s.hint}>{hint}</p>}
    </div>
  )
}

/** Up to four photos with their alt text (hooks/useImageDrafts); they need a connection. */
export function Photos({ images, noun = 'entry' }) {
  const input = useRef(null)
  if (!images.canAttach) return null
  return (
    <div className={s.tight}>
      {images.drafts.length > 0 && (
        <ul className={s.photos} aria-label="Photos to add">
          {images.drafts.map((d, i) => (
            <li key={d.id} className={s.photo}>
              <img className={s.thumb} src={d.previewUrl} alt="" />
              <Field label={`Describe photo ${i + 1}`} placeholder="What it shows" value={d.alt} onChange={(e) => images.setAlt(d.id, e.target.value)} />
              <IconButton label={`Remove photo ${i + 1}`} icon={<Icons.close size={18} />} onClick={() => images.remove(d.id)} />
            </li>
          ))}
        </ul>
      )}
      <div className={s.row}>
        <input ref={input} className={s.fileInput} type="file" accept="image/*" multiple tabIndex={-1} aria-hidden="true" onChange={images.add} />
        <Button
          variant="secondary"
          size="sm"
          icon={<Icons.plus size={16} />}
          onClick={() => input.current?.click()}
          disabled={images.full || !images.online}
        >
          {images.drafts.length ? 'Add another photo' : 'Add photos'}
        </Button>
        {!images.online && <span className={s.hint}>{`Photos need a connection. You can save this ${noun} without them.`}</span>}
      </div>
    </div>
  )
}

// What a locked column holds, as words in a read-only field: its value in the
// row being edited ("Yes", a choice, a rating's word, a figure), nothing for
// a new row (nothing of it will be logged here).
function heldText(f, value, held) {
  if (!held) return ''
  if (f.type === 'toggle') return value ? 'Yes' : 'No'
  if (f.type === 'rating') return ratingOptions(f).find((o) => o.id === value)?.label || String(value ?? '')
  return String(value ?? '')
}

/**
 * A private column whose value can't be written here (spec §8's lock: still
 * focusable, aria-disabled, read only): the value it holds, and the reason as
 * the one line under it. A measured column keeps its unit beside the figure.
 */
function LockedField({ f, value, tracker, lock, held }) {
  const numeric = !['toggle', 'text', 'choice', 'rating'].includes(f.type)
  const unit = numeric ? (tracker ? figureUnit(tracker, { field: f.key }) : f.unit) : undefined
  return <Field label={f.label || f.key} type={numeric ? 'number' : 'text'} unit={unit || undefined} value={heldText(f, value, held)} readOnly aria-disabled="true" hint={lock} />
}

function FieldControl({ f, value, onChange, tracker, lock, held }) {
  const name = f.label || f.key
  const req = f.required && f.type !== 'toggle' ? 'required' : undefined
  const labelId = useId()
  if (lock) return <LockedField f={f} value={value} tracker={tracker} lock={lock} held={held} />
  if (f.type === 'toggle') return <Checkbox label={name} checked={!!value} onChange={(e) => onChange(e.target.checked)} />
  if (f.type === 'text') return <Field label={name} note={req} value={value || ''} onChange={(e) => onChange(e.target.value)} required={!!req} />
  if (f.type === 'choice' || f.type === 'rating') {
    const options = f.type === 'rating' ? ratingOptions(f).map((o) => ({ value: o.id, label: o.label })) : (f.vocabulary || []).map((c) => ({ value: c, label: c }))
    if (options.length > SELECT_AT || options.length > 6) {
      return <Select look="sunken" label={name} lead={name} value={value || ''} onChange={onChange} options={[{ value: '', label: 'Not set' }, ...options]} />
    }
    return (
      <div className={s.tight}>
        <FieldLabel id={labelId} as="span" note={req}>
          {name}
        </FieldLabel>
        <PickGroup labelledBy={labelId} value={value || undefined} onChange={onChange} options={options} columns={Math.min(options.length, 5)} size="md" />
      </div>
    )
  }
  // A measured column is typed in the reader's unit ("lb"); any other keeps its own.
  const unit = tracker ? figureUnit(tracker, { field: f.key }) : f.unit
  return <Field label={name} note={req} type="number" unit={unit || undefined} value={value ?? ''} onChange={(e) => onChange(e.target.value)} required={!!req} />
}

/**
 * A form's row: one input per column, Same as Thursday, the required line and
 * photos. `locks` ({ [key]: words }, hooks/usePrivateInputLocks.js) locks a
 * private column that can't be written here, with its reason; an edit shows
 * the value it holds.
 */
export function FormBody({ tracker, draft, setDraft, onRepeat, repeatLabel, images, edit, missing, locks }) {
  const fields = tracker.value?.fields || []
  const errId = useId()
  return (
    <div className={s.stack}>
      {onRepeat && (
        <div className={s.row}>
          <Button variant="secondary" size="sm" onClick={onRepeat}>
            {repeatLabel}
          </Button>
        </div>
      )}
      {fields.map((f) => (
        <FieldControl key={f.key} f={f} tracker={tracker} value={draft[f.key]} onChange={(v) => setDraft({ ...draft, [f.key]: v })} lock={locks?.[f.key]} held={!!edit} />
      ))}
      {missing.length > 0 && (
        <p className={s.error} id={errId} role="alert">
          <Icons.alert size={16} />
          {`Fill in ${missing.map((m) => m.label).join(' and ')} to log this row.`}
        </p>
      )}
      {!edit && <Photos images={images} noun="row" />}
    </div>
  )
}

/**
 * A workout's row (D-28, P8.5): its columns in the workout's order
 * (workout.orderedColumns: Distance and Moving time first, then the others
 * it has on), Same as Thursday, the required line and photos, as a form's.
 * Distance is typed in the reader's unit (km or mi; a swim's or a row's m or
 * yd); Moving time is one text field taking h:mm:ss, mm:ss or minutes, its
 * `error` (dataset.js#movingError) shown once it is left or a save is tried
 * (`tried`), and `movingRef` its input (a refused save focuses it). `locks`
 * as FormBody's; a locked moving time shows its clock.
 */
export function WorkoutBody({ tracker, draft, setDraft, locks, edit, error = '', tried = false, movingRef, onRepeat, repeatLabel, images, missing = [] }) {
  const sport = sportOf(tracker)
  const columns = orderedColumns(tracker)
  const errId = useId()
  const [left, setLeft] = useState(false)
  const set = (key) => (v) => setDraft({ ...draft, [key]: v })
  return (
    <div className={s.stack}>
      {onRepeat && (
        <div className={s.row}>
          <Button variant="secondary" size="sm" onClick={onRepeat}>
            {repeatLabel}
          </Button>
        </div>
      )}
      <div className={s.grid}>
        {columns.map((f) => {
          const lock = locks?.[f.key]
          if (!isMovingField(tracker, f)) {
            const control = <FieldControl f={f} tracker={tracker} value={draft[f.key]} onChange={set(f.key)} lock={lock} held={!!edit} />
            // Another client's words, choices or yes/no take the whole line.
            return ['number', 'duration', undefined].includes(f.type) ? (
              <div key={f.key}>{control}</div>
            ) : (
              <div key={f.key} className={s.wide}>
                {control}
              </div>
            )
          }
          if (lock) return <Field key={f.key} label="Moving time" value={edit ? draft[f.key] || '' : ''} readOnly aria-disabled="true" hint={lock} />
          return (
            <Field
              key={f.key}
              ref={movingRef}
              label="Moving time"
              placeholder="h:mm:ss"
              autoComplete="off"
              value={draft[f.key] ?? ''}
              onChange={(e) => set(f.key)(e.target.value)}
              onBlur={() => setLeft(true)}
              error={error && (left || tried) ? error : undefined}
            />
          )
        })}
      </div>
      {missing.length > 0 && (
        <p className={s.error} id={errId} role="alert">
          <Icons.alert size={16} />
          {`Fill in ${missing.map((m) => m.label).join(' and ')} to log this ${sport?.noun || 'row'}.`}
        </p>
      )}
      {!edit && images && <Photos images={images} noun={sport?.noun || 'row'} />}
    </div>
  )
}

export function SessionBody({ tracker, session, setSession }) {
  const span = spanMinutes(session.startMin, session.endMin)
  const cats = categoryOptions(tracker.value?.categories || [], session.category)
  const setTime = (key) => (e) => {
    const m = parseMin(e.target.value)
    if (m != null) setSession({ ...session, [key]: m, touched: true })
  }
  return (
    <div className={s.stack}>
      <div className={s.pair}>
        <Field label="Start" type="time" value={fmtMin(session.startMin)} onChange={setTime('startMin')} step={60} />
        <Field label="End" type="time" value={fmtMin(session.endMin)} onChange={setTime('endMin')} step={60} />
      </div>
      <p className={s.line} aria-live="polite">
        <span className={s.duration}>{span ? formatDurationPadded(span * 60) : '0m'}</span>
        {crossesMidnight(session.startMin, session.endMin) ? ' · past midnight, so it counts on the day it started' : ''}
      </p>
      {cats.length > 0 && (
        <PickGroup
          label="Category"
          value={session.category || undefined}
          onChange={(c) => setSession({ ...session, category: c === session.category ? '' : c })}
          options={cats.map((c) => ({ value: c, label: c }))}
          columns={Math.min(cats.length, 3)}
        />
      )}
    </div>
  )
}

export function MatchBody({ tracker, match, setMatch, errors = null }) {
  const v = tracker.value || {}
  const versus = v.format !== 'solo'
  const scored = !!v.scoring?.key && v.entryMode !== 'cricket'
  // The result is asked whenever the game has one: picked by hand (a game on
  // your own too) or from the scores; with "No result", only when there is
  // no score to log either, so the match can still be logged.
  const askResult = resultModeOf(tracker) !== 'none' || !scored
  return (
    <div className={s.stack}>
      {askResult && (
        <PickGroup
          label="Result"
          value={match.result || undefined}
          onChange={(r) => setMatch({ ...match, result: r })}
          options={[
            { value: 'win', label: 'Won' },
            { value: 'loss', label: 'Lost' },
            { value: 'draw', label: 'Drew' },
          ]}
          columns={3}
        />
      )}
      {versus && <Field label="Against" note="optional" value={match.opponent} onChange={(e) => setMatch({ ...match, opponent: e.target.value })} />}
      {scored && (
        <div className={versus ? s.pair : undefined}>
          <Field label="Your score" type="number" value={match.mine} error={errors?.mine ? NOT_A_SCORE : undefined} onChange={(e) => setMatch({ ...match, mine: e.target.value })} />
          {versus && <Field label="Their score" type="number" value={match.theirs} error={errors?.theirs ? NOT_A_SCORE : undefined} onChange={(e) => setMatch({ ...match, theirs: e.target.value })} />}
        </div>
      )}
    </div>
  )
}
