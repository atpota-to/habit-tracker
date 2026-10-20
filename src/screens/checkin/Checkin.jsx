// The check-in (plan P3.4 to P3.6; spec §5, §8; artboards D2, D2b, D2c,
// DD2): one card at a time on the check-in surface, in FocusLayout.
//
// Phone: the FocusBar (Leave, progress, "3 of 6"), the undo strip, the card
// filling the page with the next one peeking, a line under it. Desktop (DD2):
// the same bar with Esc and the check-in's name, the undo strip as a pill,
// the queue on the left (answered rows reopen their card), the card, this
// tracker's week and last note on the right, and the keys line.
//
// hooks/useCheckinFlow.js opens the occurrence and owns every write; this
// file draws it and wires the keys (app/keyboard.js: 1 to 5 answer a
// rating, ← goes back, N adds a note, L saves it for later, Esc leaves).
// Leaving keeps the answers. The summary's chunk is fetched on mount, so a
// deploy mid check-in can't strand the last step (app/screens.jsx).
// Celebrations (a goal reached, a level up) are held while the cards are up
// and said on the summary.
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { CHECKINS_PATH, HOME_PATH, checkinDonePath, checkinSetupPath, useGoBack } from '../../app/nav.js'
import { preloadScreen } from '../../app/screens.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useCheckinFlow } from '../../hooks/useCheckinFlow.js'
import { useClock, entriesFor, trackerByUri } from '../../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../../state/checkinDevice.js'
import { holdCelebrations } from '../../state/celebrationStore.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { addDays, dayKey, hhmm } from '../../utils/checkin.js'
import { remindsHere } from '../../utils/homeModel.js'
import {
  answerReading,
  cardKindFor,
  cardMeta,
  clockOnCard,
  dayWord,
  footHintFor,
  hintFor,
  keysLine,
  lastNoteBefore,
  lastSessionBefore,
  noLabelFor,
  noteTitle,
  occurrenceEntries,
  questionFor,
  queueTitle,
  ratingOptions,
  ratingWeekNote,
  takesNote,
  weekSeries,
  weekdayName,
} from '../../utils/checkinFlow.js'
import { Button, CheckinCard, CheckinPanel, CheckinQueue, Empty, Icons, Loading, MiniBars, MiniLine, UndoStrip } from '../../ui'
import CardInput from './CardInput.jsx'
import NoteSheet from './NoteSheet.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { useCheckinName } from './useCheckinName.js'
import s from './Checkin.module.css'

const nameOf = (t) => String(t?.value?.name || '').trim() || 'This tracker'

export default function Checkin() {
  const { id } = useParams()
  const location = useLocation()
  const navigate = useNavigate()
  const [initial] = useState(() => location.state || null)
  const { name } = useCheckinName(id)
  const goBack = useGoBack(HOME_PATH)
  const isMobile = useIsMobile()
  const layout = isMobile ? 'phone' : 'desktop'
  const device = useCheckinDevice()
  const keysOn = device.keyboardShortcuts !== false

  useEffect(() => preloadScreen('CheckinDone'), [])
  // A goal reached or a level up waits for the summary: on a phone its toast
  // would sit on the card's foot and the note sheet (state/celebrationStore.js,
  // as app/overlays.js holds the composer).
  useEffect(() => holdCelebrations(), [])

  // The summary gets the occurrence and the last answer's undo plan, so its
  // strip can still undo it (spec §2.2).
  const toSummary = useCallback(
    (rkey, { last = null } = {}) => navigate(checkinDonePath(id), { replace: true, state: rkey ? { rkey, last } : null }),
    [navigate, id],
  )
  const flow = useCheckinFlow(id, { initial, onDone: toSummary, onSummary: toSummary })
  const leave = useCallback(() => {
    if (initial?.from === 'summary') toSummary(initial.rkey)
    else goBack()
  }, [initial, toSummary, goBack])
  const exit = { label: 'Leave', ariaLabel: 'Leave the check-in. Answers so far are saved', onClick: leave }

  if (flow.phase !== 'ready' || !flow.current) {
    return <NotAsking id={id} name={name} flow={flow} exit={exit} />
  }
  return <Flow id={id} name={name} flow={flow} exit={exit} layout={layout} keysOn={keysOn} />
}

/* ------------------------------------------------------------------------
   Loading, and the states with nothing to ask
   ------------------------------------------------------------------------ */

function NotAsking({ id, name, flow, exit }) {
  const titleId = useId()
  if (flow.phase === 'loading' || flow.phase === 'ready') {
    return (
      <FocusScreen name="checkin" surface="checkin" label={name} exit={exit} title={name}>
        <h1 id={titleId} className="sr">
          {name}
        </h1>
        {/* Where the card will be, so a slow first load isn't an empty page. */}
        <Loading label={`Opening ${name.toLowerCase()}`} className={s.loading}>
          <div className={s.loadingCard} aria-hidden="true" />
        </Loading>
      </FocusScreen>
    )
  }
  let title
  let text
  let action
  let icon
  if (flow.phase === 'lost') {
    // The server turned the occurrence down for good and the store undid it
    // (its toast says so too): nothing to wait for. Try again opens it afresh.
    title = 'This check-in couldn’t be saved'
    text = 'The server turned it down, so it was undone on this device. Try again, or leave and come back to it later.'
    icon = <Icons.alert size={22} />
    action = <Button onClick={flow.retry}>Try again</Button>
  } else if (flow.phase === 'missing') {
    title = 'This check-in isn’t here'
    text = 'It may have been deleted. Your check-ins are listed in You.'
    action = (
      <Button href={CHECKINS_PATH} linkAs={Link}>
        See your check-ins
      </Button>
    )
  } else if (flow.phase === 'empty') {
    title = 'Nothing to ask in this check-in'
    text = 'Its trackers are archived, auto-tracked or gone. Choose what it asks in its settings.'
    action = (
      <Button href={checkinSetupPath(id)} linkAs={Link}>
        Change what it asks
      </Button>
    )
  } else if (flow.none?.paused) {
    title = 'This check-in is paused'
    text = 'It won’t ask until you resume it.'
    action = (
      <Button href={checkinSetupPath(id)} linkAs={Link}>
        Open its settings
      </Button>
    )
  } else {
    title = 'Nothing to ask right now'
    const at = flow.none?.next instanceof Date ? flow.none.next : null
    if (flow.none?.logged) text = 'Everything it asks is logged today.'
    else if (!at) text = 'There’s nothing more to ask today.'
    else {
      const day = dayKey(at)
      const today = dayKey(new Date())
      const when = day === today ? '' : day === addDays(today, 1) ? ' tomorrow' : ` on ${weekdayName(day)}`
      // A reminder is mentioned only when this device has one on (spec §10.10).
      const remind = remindsHere(flow.checkin, deviceSettingsFor(id)) ? ' This device will remind you.' : ''
      text = `It asks next at ${hhmm(at)}${when}.${remind}`
    }
    action = (
      <Button href={HOME_PATH} linkAs={Link}>
        Home
      </Button>
    )
  }
  return (
    <FocusScreen name="checkin" labelledBy={titleId} exit={exit} title={name}>
      <h1 id={titleId} className="sr">
        {name}
      </h1>
      <Empty title={title} icon={icon} action={action} tone="plain" live={flow.phase === 'lost'} className={s.none}>
        {text}
      </Empty>
    </FocusScreen>
  )
}


/* ------------------------------------------------------------------------
   The flow
   ------------------------------------------------------------------------ */

function Flow({ id, name, flow, exit, layout, keysOn }) {
  const { current, sequence, date, today, occurrence } = flow
  const t = current.tracker
  const kind = cardKindFor(t)
  const desk = layout === 'desktop'
  const { running } = useClock()
  // This card's clock: its tracker's, started on the card's day (a clock
  // started this morning is not last night's answer).
  const mineRunning = clockOnCard(running, t.uri, date)
  const elapsed = useElapsed(kind === 'time' && running ? running.startedAt : null)
  // A time card that would stop a clock (another tracker's, or this one's
  // from another day) says so.
  const other = running && !mineRunning && kind === 'time' ? trackerByUri(running.trackerUri) : null
  const otherClock = other ? { name: nameOf(other), seconds: elapsed } : null
  const entries = entriesFor(t.uri)
  const answered = useMemo(() => occurrenceEntries(occurrence, t, entries), [occurrence, t, entries])
  const reviewing = current.status !== 'ask'
  const footHintId = useId()
  const questionRef = useRef(null)
  const [noteItem, setNoteItem] = useState(null)

  // A new card takes focus on its question, so the keyboard and a screen
  // reader start there (spec §8); the first card leaves it with <main>.
  const prevUri = useRef(current.uri)
  useEffect(() => {
    if (prevUri.current === current.uri) return
    prevUri.current = current.uri
    const raf = requestAnimationFrame(() => questionRef.current?.focus({ preventScroll: true }))
    return () => cancelAnimationFrame(raf)
  }, [current.uri])

  const catchUp = !!date && !!today && date !== today
  const catchUpDay = catchUp ? weekdayName(date) : null
  const dayWords = catchUp ? dayWord(date, today) : null
  const noLabel = noLabelFor(t, kind, { day: dayWords })
  // A no keeps no note, so a card said no to offers none.
  const canNote = takesNote(kind) && current.status !== 'skipped'
  const prevSession = kind === 'workout' ? lastSessionBefore(entries, date, { exclude: answered.map((e) => e.rkey) }) : null
  const footHint = desk ? null : footHintFor(kind, t, { rows: (reviewing ? answered : prevSession?.rows || []).length })
  let hint = hintFor(kind, { layout, dayLabel: catchUpDay })
  if (current.status === 'skipped') hint = `You said ${String(noLabel || 'not today').toLowerCase()}.`
  else if (current.status === 'logged') hint = `Logged ${catchUp ? `on ${catchUpDay}` : 'earlier today'}. Change it here if you like.`

  const openNote = () => setNoteItem(current)
  const onLater = reviewing ? flow.next : () => flow.later(current)
  const laterLabel = reviewing ? 'Next' : 'Later'
  // The real no: not on a card logged outside the check-in (its day has a
  // value), nor while this tracker's clock runs (Stop is the answer).
  const offerNo = noLabel && current.status !== 'skipped' && current.status !== 'logged' && !(kind === 'time' && mineRunning)
  const no = offerNo ? { label: noLabel, onClick: () => flow.skip(current) } : undefined

  // Keys (DD2, spec §8): off while a note is open (the sheet owns its keys).
  const options = kind === 'rating' ? ratingOptions(t) : []
  const digits = {}
  for (const o of options) if (o.value >= 1 && o.value <= 9) digits[String(o.value)] = () => (flow.busy ? undefined : flow.answer(current, { value: o.value }))
  useShortcuts(
    {
      ...digits,
      ArrowLeft: () => (flow.canBack && !flow.busy ? flow.back() : false),
      n: () => (canNote ? openNote() : false),
      l: () => (flow.busy ? undefined : onLater()),
    },
    { enabled: !noteItem },
  )

  const color = colorIdOf(t)
  const progress = flow.progress
  const progressProps = progress ? { total: progress.total, current: progress.current, color, states: progress.states } : undefined
  const step = progress ? `${progress.current} of ${progress.total}` : undefined
  const meta = cardMeta(t, kind, entries, date)
  const offProfile = t.value?.visibility !== 'public'
  const peek = !desk && flow.nextAsk ? colorIdOf(flow.nextAsk.tracker) : undefined

  const strip = flow.strip
  const stripNote = strip?.noteItem ? () => setNoteItem(strip.noteItem) : undefined
  // The strip's buttons act on the previous answer, not this card: their
  // names say whose (the card has its own "Add a note").
  const stripNoteLabel = (
    <>
      Add a note<span className="sr">{` to ${strip?.name || 'the last answer'}`}</span>
    </>
  )
  const stripUndoLabel = (
    <>
      Undo<span className="sr">{` ${strip?.name || 'the last answer'}`}</span>
    </>
  )

  const card = (
    <CheckinCard
      key={`${current.uri}:${current.status}`}
      className={s.card}
      layout={layout}
      color={color}
      icon={<TrackerGlyph tracker={t} kind={kind} size={22} />}
      name={nameOf(t)}
      offProfile={offProfile}
      meta={meta}
      question={questionFor(t, kind, { day: dayWords })}
      hint={hint}
      context={!desk && kind === 'rating' ? <RatingWeek tracker={t} entries={entries} date={date} today={today} tone="solid" /> : undefined}
      onBack={flow.back}
      backDisabled={!flow.canBack}
      onNote={canNote && (desk || !no) ? openNote : undefined}
      noteLabel={current.status === 'ask' && flow.pendingNotes[current.uri] ? 'Edit the note' : 'Add a note'}
      no={no}
      onLater={onLater}
      laterLabel={laterLabel}
      keys={desk && keysOn && !reviewing}
      peekColor={peek}
      enter={flow.enter || undefined}
      questionRef={questionRef}
    >
      {({ questionId, hintId }) => (
        <CardInput
          item={current}
          kind={kind}
          entries={entries}
          answered={answered}
          date={date}
          today={today}
          layout={layout}
          questionId={questionId}
          hintId={hintId}
          footHintId={footHint && kind === 'amount' ? footHintId : undefined}
          running={running}
          elapsed={mineRunning ? elapsed : 0}
          otherClock={otherClock}
          busy={flow.busy}
          onAnswer={(payload) => flow.answer(current, payload)}
          onNext={flow.next}
        />
      )}
    </CheckinCard>
  )

  return (
    <FocusScreen
      name="checkin"
      surface="checkin"
      label={name}
      exit={exit}
      title={name}
      progress={progressProps}
      step={step}
      context={name}
      className={s.screen}
      bodyClassName={s.flowBody}
    >
      <div className={s.stripRow} data-empty={strip ? undefined : ''}>
        <UndoStrip
          layout={layout}
          className={s.strip}
          text={strip?.text}
          onUndo={strip?.undoable ? flow.undo : undefined}
          undoLabel={stripUndoLabel}
          onNote={stripNote}
          noteLabel={stripNoteLabel}
        />
      </div>
      <div className={s.stage}>
        {desk && (
          <CheckinQueue
            className={s.side}
            title={queueTitle(date, today, flow.now)}
            items={sequence.map((x) => queueItem(x, current, occurrence, date, today, flow.show, running))}
          />
        )}
        <div className={s.cardCol}>
          {card}
          {footHint && (
            <p id={footHintId} className={s.footHint}>
              {footHint}
            </p>
          )}
        </div>
        {desk && <Context tracker={t} kind={kind} entries={entries} date={date} today={today} color={color} />}
      </div>
      {desk && keysOn && (
        <p className={s.keys} data-kbd="">
          {keysLine({ rating: kind === 'rating' ? options.length : 0, note: canNote, reviewing })}
        </p>
      )}
      <NoteSheet
        open={!!noteItem}
        onClose={() => setNoteItem(null)}
        tracker={noteItem?.tracker}
        pending={noteItem?.status === 'ask'}
        dropsOnNo={noteItem?.status === 'ask' && !!noLabelFor(noteItem.tracker, cardKindFor(noteItem.tracker))}
        initial={noteItem ? flow.noteOf(noteItem) : ''}
        onSave={async (text) => {
          const item = noteItem
          setNoteItem(null)
          await flow.saveNote(item, text)
        }}
      />
    </FocusScreen>
  )
}

/** One row of the desktop queue (DD2 "Tonight"). */
function queueItem(x, current, occurrence, date, today, show, running) {
  const t = x.tracker
  const isCurrent = x.uri === current.uri
  const base = { id: x.uri, name: nameOf(t), color: colorIdOf(t) }
  if (isCurrent) return { ...base, state: 'current' }
  if (x.status === 'ask') return { ...base, state: 'todo' }
  const kind = cardKindFor(t)
  const entries = entriesFor(t.uri)
  const reading = answerReading(t, kind, {
    status: x.status === 'logged' ? 'answered' : x.status,
    entries: occurrenceEntries(occurrence, t, entries),
    allEntries: entries,
    previous: kind === 'workout' ? lastSessionBefore(entries, date, { exclude: occurrenceEntries(occurrence, t, entries).map((e) => e.rkey) }) : null,
    running: clockOnCard(running, t.uri, date),
    date,
    today,
  })
  return { ...base, state: 'done', reading: reading.value, onSelect: () => show(x.uri) }
}

/* ------------------------------------------------------------------------
   Context (desktop's right column; the rating's week on a phone card)
   ------------------------------------------------------------------------ */

function RatingWeek({ tracker, entries, date, today, tone }) {
  const series = weekSeries(tracker, entries, date, { today })
  const opts = ratingOptions(tracker)
  const word = (v) => opts.find((o) => o.value === Math.round(v))?.label || String(v)
  return (
    <MiniLine
      values={series.values}
      labels={series.labels}
      longLabels={series.longLabels}
      todayIndex={series.todayIndex}
      pending={series.todayEmpty}
      min={opts[0]?.value ?? 1}
      max={opts[opts.length - 1]?.value ?? 5}
      tone={tone}
      format={word}
    />
  )
}

function Context({ tracker, kind, entries, date, today, color }) {
  const name = nameOf(tracker)
  const panels = []
  if (kind === 'rating') {
    const series = weekSeries(tracker, entries, date, { today })
    panels.push(
      <CheckinPanel key="week" title={`${name}, this week`} note={ratingWeekNote(tracker, series) || undefined}>
        <RatingWeek tracker={tracker} entries={entries} date={date} today={today} tone="dark" />
      </CheckinPanel>,
    )
  } else if (kind === 'amount' || kind === 'count' || kind === 'time') {
    const series = weekSeries(tracker, entries, date, { today })
    if (series.values.some((v) => v != null)) {
      const unit = kind === 'time' ? 'm' : String(tracker.value?.unit || '').trim()
      panels.push(
        <CheckinPanel key="week" title={`${name}, this week`}>
          <MiniBars
            values={series.values}
            labels={series.labels}
            longLabels={series.longLabels}
            todayIndex={series.todayIndex}
            pending={series.todayEmpty}
            tone="dark"
            format={(v) => (kind === 'time' ? `${v}m` : unit ? `${v} ${unit}` : String(v))}
          />
        </CheckinPanel>,
      )
    }
  } else if (kind === 'yesno') {
    const series = weekSeries(tracker, entries, date, { today })
    const kept = series.values.slice(0, series.todayIndex).filter((v) => v > 0).length
    const days = series.todayIndex
    if (days > 0) panels.push(<CheckinPanel key="week" title={`${name}, this week`} text={`Done ${kept} of ${days} ${days === 1 ? 'day' : 'days'} so far.`} />)
  }
  const note = lastNoteBefore(entries, date)
  if (note && kind !== 'workout') panels.push(<CheckinPanel key="note" title={noteTitle(note.date, date)} text={note.text} />)
  if (!panels.length) return <div className={s.side} aria-hidden="true" />
  return (
    <aside className={s.side} aria-label="Context" data-label={color}>
      {panels}
    </aside>
  )
}

/** Seconds since `startedAt`, ticking once a second while it is set. */
function useElapsed(startedAt) {
  const [now, setNow] = useState(() => Date.now())
  useEffect(() => {
    if (!startedAt) return undefined
    setNow(Date.now())
    const iv = setInterval(() => setNow(Date.now()), 1000)
    return () => clearInterval(iv)
  }, [startedAt])
  if (!startedAt) return 0
  return Math.max(0, Math.floor((now - Date.parse(startedAt)) / 1000))
}
