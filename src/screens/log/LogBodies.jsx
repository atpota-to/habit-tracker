// The log sheet's inputs, one per kind of tracker (D4b; spec §10.3 for the
// kinds the artboards don't draw). Each is controlled: the sheet
// (LogSheet.jsx) holds the state and writes through the store.
import { useId, useRef } from 'react'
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
  TextArea,
  YesNoInput,
} from '../../ui'
import { ratingOptions, SELECT_AT } from '../../utils/dataset.js'
import { paceFor } from '../../utils/kept.js'
import { fmtShort } from '../../utils/readings.js'
import { fmtMin, parseMin, spanMinutes, crossesMidnight, categoryOptions } from '../../utils/timeEntry.js'
import { formatDurationPadded } from '../../utils/duration.js'
import s from './LogSheet.module.css'

const decimalsOf = (step) => {
  const t = String(step)
  return t.includes('e-') ? Number(t.split('e-')[1]) : (t.split('.')[1] || '').length
}

export function AmountBody({ tracker, plan, value, onChange, color, inputRef }) {
  const unit = plan.unit
  const d = decimalsOf(plan.step)
  return (
    <div className={s.tight}>
      <AmountInput
        ref={inputRef}
        value={value}
        onChange={onChange}
        step={plan.step}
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

export function ListBody({ kind, tracker, text, setText, title, setTitle, choice, setChoice, images, edit, describedBy, inputRef }) {
  const vocab = tracker.value?.vocabulary || []
  const choices = choice && !vocab.includes(choice) ? [choice, ...vocab] : vocab
  return (
    <div className={s.stack}>
      {kind === 'choice' &&
        (choices.length > SELECT_AT ? (
          <Select look="sunken" label="Pick one" value={choice} onChange={setChoice} options={[{ value: '', label: 'Pick one' }, ...choices.map((c) => ({ value: c, label: c }))]} />
        ) : choices.length ? (
          <PickGroup label="Pick one" value={choice} onChange={setChoice} options={choices.map((c) => ({ value: c, label: c }))} columns={Math.min(3, choices.length)} />
        ) : (
          <p className={s.hint}>No words to pick from yet. Add them in settings, or write a note.</p>
        ))}
      {kind !== 'choice' && <Field label="Title" note="optional" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={300} />}
      <TextArea
        ref={inputRef}
        label={kind === 'choice' ? 'Note' : 'Entry'}
        note={kind === 'choice' ? 'optional' : undefined}
        placeholder={kind === 'choice' ? 'Anything to add?' : 'What happened?'}
        rows={kind === 'composer' ? 6 : 3}
        maxLength={3000}
        value={text}
        onChange={(e) => setText(e.target.value)}
        aria-describedby={describedBy}
      />
      {!edit && <Photos images={images} />}
    </div>
  )
}

function FieldControl({ f, value, onChange }) {
  const name = f.label || f.key
  const req = f.required && f.type !== 'toggle' ? 'required' : undefined
  const labelId = useId()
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
  return <Field label={name} note={req} type="number" unit={f.unit} value={value ?? ''} onChange={(e) => onChange(e.target.value)} required={!!req} />
}

export function FormBody({ tracker, draft, setDraft, onRepeat, repeatLabel, images, edit, missing }) {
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
        <FieldControl key={f.key} f={f} value={draft[f.key]} onChange={(v) => setDraft({ ...draft, [f.key]: v })} />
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

export function MatchBody({ tracker, match, setMatch }) {
  const v = tracker.value || {}
  const versus = v.format !== 'solo'
  const scored = !!v.scoring?.key && v.entryMode !== 'cricket'
  return (
    <div className={s.stack}>
      {versus && (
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
          <Field label="Your score" type="number" value={match.mine} onChange={(e) => setMatch({ ...match, mine: e.target.value })} />
          {versus && <Field label="Their score" type="number" value={match.theirs} onChange={(e) => setMatch({ ...match, theirs: e.target.value })} />}
        </div>
      )}
    </div>
  )
}
