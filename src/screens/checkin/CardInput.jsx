// The input inside one check-in card, by kind (spec §5 CheckinCard, §10.3):
// rating (D2), amount (D2b), workout (D2c), and yes/no, count, note, choice,
// clock, game and project built from the same anatomy. It only draws and
// collects; `onAnswer(payload)` hands the answer to hooks/useCheckinFlow.js,
// which writes it with the store's action for the kind.
//
// A card that switches what it shows (the workout's "Change it first", the
// clock's "Log a time instead") moves focus to the first thing of the new
// view, and back to the switch when it closes (WCAG 2.4.3), so nothing drops
// focus to the page.
import { forwardRef, useEffect, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  AmountInput,
  Button,
  ClockFace,
  CountInput,
  NoteInput,
  Pick,
  PickGroup,
  RatingInput,
  RepeatForm,
  YesNoInput,
} from '../../ui'
import { projectMilestoneStatus } from '../../state/trackerStore.js'
import { rowToDraft } from '../../utils/dataset.js'
import { formatDurationPadded } from '../../utils/duration.js'
import { hhmm } from '../../utils/checkin.js'
import { trackerPath } from '../../app/nav.js'
import {
  amountPicks,
  amountSeed,
  amountStart,
  categoriesOf,
  clockOnCard,
  countPicks,
  dailyTarget,
  dayEntry,
  dayWord,
  lastSessionBefore,
  ratingOptions,
  realValue,
  sameAsTitle,
  sessionRows,
  stepFor,
  vocabularyOf,
} from '../../utils/checkinFlow.js'
import { fmtShort } from '../../utils/readings.js'
import { figureDecimals, figureUnit, isMeasured, storedToDisplayNumber } from '../../utils/figures.js'
import { inputText, typedToStored } from '../../utils/figureHelpers.js'
import { viewerSystem } from '../../utils/units.js'
import { sportOf } from '../../utils/workout.js'
import WorkoutForm from './WorkoutForm.jsx'
import s from './Checkin.module.css'

const nameOf = (t) => String(t?.value?.name || '').trim() || 'This tracker'
// Minutes, worded as durations are everywhere (spec §7: "1h 06m").
const MINUTE_PICKS = [15, 30, 60].map((m) => ({ value: m, label: formatDurationPadded(m * 60) }))

/** Focus `get()` after the next paint, once a switch has asked for it. */
function useFocusAfter(dep) {
  const target = useRef(null)
  useEffect(() => {
    const get = target.current
    if (!get) return undefined
    target.current = null
    const raf = requestAnimationFrame(() => get()?.focus({ preventScroll: false }))
    return () => cancelAnimationFrame(raf)
  }, [dep])
  return (get) => {
    target.current = get
  }
}

/**
 * Props
 *   item        the sequence item { uri, tracker, status }
 *   kind        utils/checkinFlow.js#cardKindFor
 *   entries     the tracker's entries (all)
 *   answered    what this occurrence wrote for it (occurrenceEntries)
 *   date, today the occurrence's day and today
 *   layout      'phone' | 'desktop'
 *   questionId, hintId    from CheckinCard, for the inputs' names
 *   footHintId  the line under the card on a phone (an amount's "Drag the number")
 *   running     the store's runningTimer; elapsed: its seconds;
 *               otherClock: { name, seconds } when it is another tracker's
 *   busy        a write is in flight
 *   onAnswer(payload), onNext (a card you went back to: keep it and go on)
 */
const CardInput = forwardRef(function CardInput(
  { item, kind, entries = [], answered = [], date, today, layout = 'phone', questionId, hintId, footHintId, running, elapsed = 0, otherClock = null, busy, onAnswer, onNext },
  ref,
) {
  const t = item.tracker
  const name = nameOf(t)
  const reviewing = item.status !== 'ask'
  const scale = t.value?.scale || 0
  // A measured amount reads in the reader's unit ("km" or "mi").
  const unit = isMeasured(t) ? figureUnit(t) : String(t.value?.unit || '').trim()

  if (kind === 'rating') {
    const v = realValue(t, dayEntry(entries, date))
    return (
      <RatingInput
        ref={ref}
        options={ratingOptions(t)}
        value={reviewing && v != null ? Math.round(v) : null}
        onChange={(value) => !busy && onAnswer({ value })}
        labelledBy={questionId}
        describedBy={hintId}
        layout={layout}
      />
    )
  }

  if (kind === 'yesno') {
    const v = realValue(t, dayEntry(entries, date))
    return (
      <YesNoInput
        ref={ref}
        value={reviewing && v != null ? (v > 0 ? 'yes' : 'no') : null}
        onYes={() => !busy && onAnswer({ value: 1 })}
        onNo={() => !busy && onAnswer({ value: 0 })}
        labelledBy={questionId}
        layout={layout}
      />
    )
  }

  if (kind === 'count') return <CountCard ref={ref} t={t} entries={entries} date={date} name={name} unit={unit} busy={busy} onAnswer={onAnswer} />
  if (kind === 'amount') {
    return <AmountCard ref={ref} t={t} entries={entries} date={date} name={name} unit={unit} scale={scale} footHintId={footHintId} busy={busy} onAnswer={onAnswer} />
  }
  if (kind === 'note') return <NoteCard ref={ref} t={t} answered={answered} questionId={questionId} busy={busy} onAnswer={onAnswer} layout={layout} />
  if (kind === 'choice') {
    const chosen = String(answered[answered.length - 1]?.value?.choice || '')
    const words = vocabularyOf(t)
    return (
      <div className={s.choices} role="group" aria-labelledby={questionId} aria-describedby={hintId}>
        {words.map((w, i) => (
          <Pick key={w} ref={i === 0 ? ref : undefined} onCard selected={chosen ? w === chosen : undefined} onClick={() => !busy && onAnswer({ choice: w })}>
            {w}
          </Pick>
        ))}
      </div>
    )
  }
  if (kind === 'workout') {
    return (
      <WorkoutCard
        ref={ref}
        t={t}
        entries={entries}
        answered={answered}
        date={date}
        today={today}
        reviewing={reviewing}
        layout={layout}
        busy={busy}
        onAnswer={onAnswer}
        onNext={onNext}
      />
    )
  }
  if (kind === 'time') {
    return (
      <TimeCard
        ref={ref}
        t={t}
        name={name}
        entries={entries}
        answered={answered}
        date={date}
        today={today}
        reviewing={reviewing}
        running={running}
        elapsed={elapsed}
        otherClock={otherClock}
        layout={layout}
        busy={busy}
        onAnswer={onAnswer}
        onNext={onNext}
      />
    )
  }
  if (kind === 'project') return <ProjectCard ref={ref} t={t} name={name} reviewing={reviewing} busy={busy} onAnswer={onAnswer} onNext={onNext} />
  // A game: its scorecard lives on its page. A game logged there for this
  // day counts as the answer when you come back (hooks/useCheckinFlow.js).
  const word = dayWord(date, today) || 'today'
  if (reviewing) {
    const when = word === 'today' || word === 'yesterday' ? word : `on ${word}`
    return (
      <div className={s.simple}>
        <p className={s.simpleText}>{`Played ${when}. Scores are on its page.`}</p>
        <Button ref={ref} variant="on-solid" full onClick={onNext}>
          Keep it
        </Button>
      </div>
    )
  }
  return (
    <div className={s.simple}>
      <p className={s.simpleText}>{`Scores are kept on its page. A game you log there ${word === 'today' ? 'today' : `for ${word}`} counts here.`}</p>
      <Button ref={ref} variant="on-solid" full href={trackerPath(t.uri)} linkAs={Link}>
        {`Open ${name}`}
      </Button>
    </div>
  )
})

export default CardInput

const CountCard = forwardRef(function CountCard({ t, entries, date, name, unit, busy, onAnswer }, ref) {
  const today = realValue(t, dayEntry(entries, date))
  const [n, setN] = useState(today ?? 0)
  const target = dailyTarget(t)
  const step = Number(t.value?.entry?.step) > 0 ? Number(t.value.entry.step) : 1
  return (
    <CountInput
      ref={ref}
      value={n}
      onChange={setN}
      step={step}
      unit={unit || undefined}
      target={target != null ? `of ${fmtShort(target, t.value?.scale || 0)}` : undefined}
      label={unit ? `${name}, ${unit} today` : `${name} today`}
      picks={countPicks(t)}
      onLog={(v) => !busy && onAnswer({ value: v })}
    />
  )
})

const AmountCard = forwardRef(function AmountCard({ t, entries, date, name, unit, scale, footHintId, busy, onAnswer }, ref) {
  // A measured amount works in display numbers (km or miles) at its unit's
  // places; what it starts on and its picks carry their stored integers, so
  // a figure logged as it was offered is written exactly.
  const measured = isMeasured(t)
  const [v, setV] = useState(() => amountStart(t, entries, date))
  const [zero, setZero] = useState(false)
  const cfg = t.value?.entry || {}
  const picks = amountPicks(t, entries, date)
  // A change of system while the card is up (a resync bringing the account's
  // Units choice) moves the held figure into it through its stored integer,
  // as the log sheet does, rather than saving it as if typed in the new one.
  // The seeds it may have come from are kept in the system they were read in.
  const system = viewerSystem()
  const held = useRef({ system, seeds: [] })
  useEffect(() => {
    const was = held.current
    const seed = measured ? amountSeed(t, entries, date) : null
    const seeds = [seed, ...picks.map((p) => ({ display: p.value, stored: p.stored }))].filter((x) => x && Number.isInteger(x.stored))
    held.current = { system, seeds }
    if (!measured || was.system === system) return
    setV((cur) => {
      const n = Number(cur)
      if (!Number.isFinite(n)) return cur
      const stored = typedToStored(t, n, { system: was.system, seeds: was.seeds })
      if (stored == null) return cur
      return Number(inputText(t, storedToDisplayNumber(t, stored, { system }), { system }))
    })
  })
  let lo = Number.isFinite(cfg.min) ? cfg.min / 10 ** scale : 0
  let hi = Number.isFinite(cfg.max) ? cfg.max / 10 ** scale : undefined
  if (measured) {
    lo = Number.isFinite(cfg.min) ? storedToDisplayNumber(t, cfg.min) : 0
    hi = Number.isFinite(cfg.max) ? storedToDisplayNumber(t, cfg.max) : undefined
  }
  const storedFor = (val) => {
    if (!measured) return undefined
    const typed = inputText(t, val)
    const seed = amountSeed(t, entries, date)
    if (seed && Number.isInteger(seed.stored) && inputText(t, seed.display) === typed) return seed.stored
    const pick = picks.find((p) => Number.isInteger(p.stored) && inputText(t, p.value) === typed)
    return pick ? pick.stored : undefined
  }
  return (
    <>
      <AmountInput
        ref={ref}
        value={v}
        onChange={(n) => {
          setV(n)
          if (n > 0) setZero(false)
        }}
        step={stepFor(t)}
        {...(measured ? { decimals: figureDecimals(t) } : {})}
        min={lo}
        max={hi}
        unit={unit || undefined}
        label={unit ? `${name}, in ${unit}` : name}
        picks={picks}
        hintId={footHintId}
        onLog={(val) => {
          if (busy) return
          // A 0 is never logged: "no" on an amount is the real no (D-2).
          if (!(val > 0)) setZero(true)
          else if (measured) onAnswer({ value: val, stored: storedFor(val) })
          else onAnswer({ value: val })
        }}
      />
      <p className={s.cardNote} role="status">
        {zero ? 'Set an amount above 0 first, or say no below.' : ''}
      </p>
    </>
  )
})

const NoteCard = forwardRef(function NoteCard({ t, answered, questionId, busy, onAnswer, layout }, ref) {
  const prev = answered[answered.length - 1]
  const [text, setText] = useState(() => String(prev?.value?.note || ''))
  return (
    <NoteInput
      ref={ref}
      value={text}
      onChange={setText}
      onLog={(v) => !busy && onAnswer({ text: v })}
      logLabel={prev ? 'Save the note' : 'Log the note'}
      labelledBy={questionId}
      placeholder={`A line for ${String(t.value?.name || 'today').toLowerCase()}`}
      rows={layout === 'desktop' ? 4 : 5}
      maxLength={3000}
    />
  )
})

const WorkoutCard = forwardRef(function WorkoutCard({ t, entries, answered, date, today, reviewing, layout, busy, onAnswer, onNext }, ref) {
  const fields = t.value?.fields || []
  const mine = answered.map((e) => e.rkey)
  const prev = reviewing && answered.length ? { date, rows: answered } : lastSessionBefore(entries, date, { exclude: mine })
  const [editing, setEditing] = useState(!prev)
  const wrap = useRef(null)
  const focusAfter = useFocusAfter(editing)
  // Each draft keeps the row it came from (`seeds`), so a measured cell left
  // as it read writes its stored figure back unchanged. A workout's moving
  // time drafts as its clock ("52:10"); Same again logs the stored seconds.
  const drafts = prev ? prev.rows.map((e) => rowToDraft(fields, e, { tracker: t })) : []
  const sport = sportOf(t)
  const log = (rows) => !busy && onAnswer({ rows })
  if (editing) {
    return (
      <WorkoutForm
        tracker={t}
        fields={fields}
        drafts={drafts}
        seeds={prev ? prev.rows : []}
        onLog={log}
        onCancel={
          prev
            ? () => {
                focusAfter(() => wrap.current?.querySelector('section > button:last-of-type'))
                setEditing(false)
              }
            : undefined
        }
        logWord={reviewing ? 'Save' : 'Log'}
        busy={busy}
        layout={layout}
        focusOnMount={!!prev}
        sport={sport}
      />
    )
  }
  const keep = reviewing && answered.length
  return (
    <div
      ref={(el) => {
        wrap.current = el
        if (typeof ref === 'function') ref(el)
        else if (ref) ref.current = el
      }}
      className={s.repeat}
    >
      <RepeatForm
        title={keep ? 'What you logged' : sameAsTitle(prev.date, today || date)}
        rows={sessionRows(t, prev.rows).map(({ id, name, detail }) => ({ id, name, detail }))}
        repeatLabel={keep ? 'Keep it' : 'Log the same again'}
        onRepeat={() => (keep ? onNext?.() : log(prev.rows.map((e) => e.value?.fields || [])))}
        editLabel={keep ? 'Change it' : 'Change it first'}
        onEdit={() => setEditing(true)}
      />
    </div>
  )
})

const TimeCard = forwardRef(function TimeCard({ t, name, entries, answered, date, today, reviewing, running, elapsed, otherClock, layout, busy, onAnswer, onNext }, ref) {
  const cats = categoriesOf(t)
  // Only a clock started on this card's day shows here with its Stop: a
  // session is dated by its start, so this tracker's clock started this
  // morning leaves last night's catch-up card logging a time for that night.
  const mineRunning = clockOnCard(running, t.uri, date)
  // Another day's card (last night's catch-up) logs a time: a clock started
  // now can't belong to that day.
  const catchUp = !!date && !!today && date !== today
  const logged = reviewing && answered.length > 0
  const loggedSecs = answered.reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
  const [category, setCategory] = useState(() => (mineRunning ? running.category : null) || answered[0]?.value?.choice || cats[0] || null)
  const [mode, setMode] = useState(() => (logged ? 'logged' : catchUp ? 'amount' : 'clock'))
  const [minutes, setMinutes] = useState(() => (loggedSecs ? Math.round(loggedSecs / 60) : 30))
  const wrap = useRef(null)
  const focusAfter = useFocusAfter(mode)
  useEffect(() => {
    if (mineRunning && running.category) setCategory(running.category)
  }, [mineRunning, running?.category])
  const dayTotal = entries.filter((e) => e.value?.date === date).reduce((n, e) => n + (Number(e.value?.value) || 0), 0)
  const options = cats.map((c) => ({ value: c, label: c }))
  const setRef = (el) => {
    wrap.current = el
    if (typeof ref === 'function') ref(el)
    else if (ref) ref.current = el
  }
  const switchTo = (next, focus) => {
    focusAfter(focus)
    setMode(next)
  }

  if (mineRunning) {
    return (
      <ClockFace
        running
        elapsed={elapsed}
        line={`Since ${hhmm(new Date(running.startedAt)) || ''}`.trim()}
        timerLabel={name}
        categories={options}
        category={running.category || category}
        onStop={() => !busy && onAnswer({ stop: true })}
      />
    )
  }
  if (mode === 'logged') {
    const rows = answered.map((e, i) => ({ id: e.rkey || `s${i}`, name: String(e.value?.choice || '').trim() || 'Session', detail: formatDurationPadded(Number(e.value?.value) || 0) }))
    return (
      <div ref={setRef} className={s.repeat}>
        <RepeatForm
          title="What you logged"
          rows={rows}
          repeatLabel="Keep it"
          onRepeat={() => onNext?.()}
          editLabel="Change it"
          onEdit={() => switchTo('amount', () => wrap.current?.querySelector('[role="slider"]'))}
        />
      </div>
    )
  }
  if (mode === 'amount') {
    const back = logged ? 'logged' : catchUp ? null : 'clock'
    const logLabel = minutes ? `${logged ? 'Save' : 'Log'} ${formatDurationPadded(minutes * 60)}` : logged ? 'Save' : 'Log'
    const log = () => !busy && minutes > 0 && onAnswer({ seconds: minutes * 60, category })
    const backButton = back && (
      <Button
        variant="on-solid-outline"
        size="sm"
        data-switch=""
        onClick={() => switchTo(back, () => wrap.current?.querySelector(back === 'logged' ? 'section > button:last-of-type' : '[data-switch]'))}
      >
        {back === 'logged' ? 'Cancel' : 'Use the clock instead'}
      </Button>
    )
    // Desktop: the way back and Log share a row (as the workout form's
    // Cancel and Log), so the card and its foot fit a 800px window.
    const desk = layout === 'desktop'
    return (
      <div ref={setRef} className={s.timeStack} data-mode="amount">
        {options.length > 0 && <PickGroup label="Category" options={options} value={category} onChange={setCategory} onCard columns={Math.min(3, options.length)} />}
        <AmountInput
          value={minutes}
          onChange={setMinutes}
          step={5}
          min={0}
          max={24 * 60}
          unit="minutes"
          label={`${name}, in minutes`}
          picks={MINUTE_PICKS}
          logLabel={logLabel}
          showLog={!desk}
          onLog={log}
        />
        {desk ? (
          <div className={s.wActions}>
            {backButton}
            <Button variant="on-solid" full onClick={log}>
              {logLabel}
            </Button>
          </div>
        ) : (
          backButton
        )}
      </div>
    )
  }
  const word = dayWord(date, today) || 'today'
  const line = otherClock
    ? `Starting it stops ${otherClock.name} at ${formatDurationPadded(otherClock.seconds)}.`
    : dayTotal
      ? `${formatDurationPadded(dayTotal)} ${word}`
      : `Nothing yet ${word}`
  return (
    <div ref={setRef} className={s.timeStack}>
      <ClockFace
        elapsed={0}
        line={line}
        timerLabel={name}
        startLabel="Start the clock"
        categories={options}
        category={category}
        onCategory={setCategory}
        onStart={() => !busy && onAnswer({ start: true, category })}
      />
      <Button
        variant="on-solid-outline"
        size="sm"
        data-switch=""
        onClick={() => switchTo('amount', () => wrap.current?.querySelector('[role="slider"]'))}
      >
        Log a time instead
      </Button>
    </div>
  )
})

const ProjectCard = forwardRef(function ProjectCard({ t, name, reviewing, busy, onAnswer, onNext }, ref) {
  const steps = projectMilestoneStatus(t)
  const nextStep = steps.filter((m) => !m.done && !m.linked).sort((a, b) => (a.order ?? 0) - (b.order ?? 0))[0]
  if (reviewing) {
    return (
      <div className={s.simple}>
        <p className={s.simpleText}>A step is ticked off. Change steps on its page.</p>
        <Button ref={ref} variant="on-solid" full onClick={onNext}>
          Keep it
        </Button>
      </div>
    )
  }
  if (!nextStep) {
    return (
      <div className={s.simple}>
        <p className={s.simpleText}>No step to tick off here. Its page has every step.</p>
        <Button ref={ref} variant="on-solid" full href={trackerPath(t.uri)} linkAs={Link}>
          {`Open ${name}`}
        </Button>
      </div>
    )
  }
  return (
    <div className={s.simple}>
      <p className={s.simpleText}>{`Next step: ${nextStep.title}`}</p>
      <Button ref={ref} variant="on-solid" full onClick={() => !busy && onAnswer({ milestoneId: nextStep.id })}>
        {`Mark ${nextStep.title} done`}
      </Button>
    </div>
  )
})
