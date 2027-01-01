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
//
// The tab reads the check-in's name ("Evening check-in · Ethogram"), since
// the h1 is the card's question. A card the summary reopened goes back to it
// naming that card (Esc, or its answer), so the summary can put focus back
// on the card's row (spec §8).
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { CHECKINS_PATH, HOME_PATH, checkinDonePath, checkinSetupPath, useGoBack } from '../../app/nav.js'
import { preloadScreen } from '../../app/screens.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { titleFor, useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useCheckinFlow } from '../../hooks/useCheckinFlow.js'
import { useRemindersLive } from '../../hooks/useRemindersLive.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useClock, entriesFor, spaceOf, trackerByUri, usePartsState } from '../../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../../state/checkinDevice.js'
import { useOnline } from '../../state/syncStore.js'
import { holdCelebrations } from '../../state/celebrationStore.js'
import { colorIdOf, emojiFor } from '../../utils/trackerGlyph.js'
import { measuredFigure } from '../../utils/figures.js'
import { formatFixed } from '../../utils/format.js'
import { addDays, dayKey } from '../../utils/checkin.js'
import { clockTime } from '../../utils/timeOfDay.js'
import { remindsHere } from '../../utils/homeModel.js'
import {
  answerReading,
  cardEnter,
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
  useDocumentTitle(titleFor(name))

  useEffect(() => preloadScreen('CheckinDone'), [])
  // A goal reached or a level up waits for the summary: on a phone its toast
  // would sit on the card's foot and the note sheet (state/celebrationStore.js,
  // as app/overlays.js holds the composer).
  useEffect(() => holdCelebrations(), [])

  // The summary gets the occurrence and the last answer's undo plan, so its
  // strip can still undo it (spec §2.2), and the card it reopened (if it
  // did), whose row takes focus there again.
  const reopened = initial?.from === 'summary' ? initial.card || null : null
  const toSummary = useCallback(
    (rkey, { last = null } = {}) => navigate(checkinDonePath(id), { replace: true, state: rkey ? { rkey, last, card: reopened } : null }),
    [navigate, id, reopened],
  )
  const flow = useCheckinFlow(id, { initial, onDone: toSummary, onSummary: toSummary })
  const leave = useCallback(() => {
    if (initial?.from === 'summary') toSummary(initial.rkey)
    else goBack()
  }, [initial, toSummary, goBack])
  const exit = { label: 'Leave', ariaLabel: 'Leave the check-in. Answers so far are saved', onClick: leave }
  const titleId = useId()

  // A lost occurrence's Try again takes its own button away while it opens
  // afresh: focus waits on <main>. When the server turns the occurrence down
  // (the card that had focus goes with it), or a retry is lost again, focus
  // comes to Try again, unless it is already somewhere on the page (spec §8).
  // The store's toast is what says it couldn't be saved.
  const retryRef = useRef(null)
  const retry = useCallback(() => {
    document.getElementById('main')?.focus({ preventScroll: true })
    flow.retry()
  }, [flow.retry]) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (flow.phase !== 'lost') return
    const at = document.activeElement
    if (!at || at === document.body || at.id === 'main') retryRef.current?.focus({ preventScroll: true })
  }, [flow.phase])
  // Not loaded (the first load failed, or the check-ins record couldn't be
  // read): the card says so, so the app's toast stands aside, and its Try
  // again stays (busy) while the account loads again; once it lands focus
  // waits on <main> as the occurrence opens (hooks/useLoadRetry).
  const again = useLoadRetry('checkin', flow.phase === 'unloaded' || flow.phase === 'unread', { retry: flow.retry })

  // One <main> for every phase (loading, the cards, the states with nothing
  // to ask), so the focus the route gave it on arrival stays when the
  // occurrence opens (spec §8): only its children change. Each is drawn on
  // the check-in's page, as its boot screen is, so one that can't open (a
  // failed first load) doesn't flip to a light page.
  const asking = flow.phase === 'ready' && !!flow.current
  const waiting = !asking && (flow.phase === 'loading' || flow.phase === 'ready')
  let screen
  if (asking) {
    const progress = flow.progress
    screen = {
      surface: 'checkin',
      label: name,
      progress: progress ? { total: progress.total, current: progress.current, color: colorIdOf(flow.current.tracker), states: progress.states } : undefined,
      step: progress ? `${progress.current} of ${progress.total}` : undefined,
      context: name,
      className: s.screen,
      bodyClassName: s.flowBody,
    }
  } else if (waiting) screen = { surface: 'checkin', label: name, bodyClassName: s.loadingBody }
  else screen = { surface: 'checkin', labelledBy: titleId }

  return (
    <FocusScreen name="checkin" exit={exit} title={name} {...screen}>
      {asking ? (
        <Flow name={name} flow={flow} layout={layout} keysOn={keysOn} />
      ) : (
        <NotAsking id={id} name={name} flow={flow} titleId={titleId} onRetry={retry} retryRef={retryRef} again={again} />
      )}
    </FocusScreen>
  )
}

/* ------------------------------------------------------------------------
   Loading, and the states with nothing to ask
   ------------------------------------------------------------------------ */

function NotAsking({ id, name, flow, titleId, onRetry, retryRef, again }) {
  // A reminder is mentioned only when this device has one on and it can
  // reach it (spec §10.10; the setup row's conditions).
  const remindersLive = useRemindersLive(deviceSettingsFor(id).remind === true)
  const online = useOnline()
  if (flow.phase === 'loading' || flow.phase === 'ready') {
    return (
      <>
        <h1 id={titleId} className="sr">
          {name}
        </h1>
        {/* Where the card will be, so a slow first load isn't an empty page. */}
        <Loading label={`Opening ${name.toLowerCase()}`} className={s.loading}>
          <div className={s.loadingCard} aria-hidden="true" />
        </Loading>
      </>
    )
  }
  let title
  let text
  let action
  let icon
  let live = false
  const tryAgain = online !== false && (
    <Button ref={again.ref} busy={again.busy} busyLabel="Loading" onClick={again.retry}>
      Try again
    </Button>
  )
  const home = (
    <Button variant={online === false ? 'primary' : 'secondary'} href={HOME_PATH} linkAs={Link}>
      Home
    </Button>
  )
  if (flow.phase === 'lost') {
    // The server turned the occurrence down for good and the store undid it.
    // Its toast says so (and is what a screen reader hears), so this card
    // only says what to do. Try again opens it afresh.
    title = 'This check-in couldn’t be saved'
    text = 'Try again, or leave and come back to it later.'
    icon = <Icons.alert size={22} />
    action = (
      <Button ref={retryRef} onClick={onRetry}>
        Try again
      </Button>
    )
  } else if (flow.phase === 'unloaded') {
    // The first load failed and nothing was cached: nothing to open yet.
    // Offline, Try again could only fail: it loads when the device is back.
    title = 'Your trackers didn’t load'
    text = online === false ? 'They load when you’re back online.' : 'Check the connection and try again.'
    icon = <Icons.alert size={22} />
    live = true
    action = (
      <>
        {tryAgain}
        {home}
      </>
    )
  } else if (flow.phase === 'unread') {
    // The check-ins record couldn't be read: whether this one is there isn't
    // known yet (the check-ins list's words).
    title = 'Your check-ins haven’t loaded yet'
    text = online === false ? 'You’re offline, so this device can’t read them yet.' : 'This device couldn’t read them just now.'
    icon = <Icons.alert size={22} />
    live = true
    action = (
      <>
        {tryAgain}
        {home}
      </>
    )
  } else if (flow.phase === 'missing') {
    title = 'This check-in isn’t here'
    text = 'It may have been deleted.'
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
      const remind = remindsHere(flow.checkin, deviceSettingsFor(id), remindersLive) ? ' This device will remind you.' : ''
      text = `It asks next at ${clockTime(at)}${when}.${remind}`
    }
    action = (
      <Button href={HOME_PATH} linkAs={Link}>
        Home
      </Button>
    )
  }
  return (
    <>
      <h1 id={titleId} className="sr">
        {name}
      </h1>
      <Empty key={live ? again.attempt : undefined} title={title} icon={icon} action={action} tone="plain" className={s.none} live={live}>
        {text}
      </Empty>
    </>
  )
}


/* ------------------------------------------------------------------------
   The flow
   ------------------------------------------------------------------------ */

function Flow({ name, flow, layout, keysOn }) {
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

  // Which way this card came in, known in the render that draws it, so the
  // card it replaces can leave the same way in the same commit
  // (ui/CheckinCard "leaves"; owner, 2026-12-29). The same tracker's card
  // drawn again (its status changed) doesn't come in at all.
  const cardKey = `${current.uri}:${current.status}`
  const came = useRef({ key: cardKey, uri: current.uri, enter: undefined })
  if (came.current.key !== cardKey) {
    came.current = { key: cardKey, uri: current.uri, enter: cardEnter(came.current.uri, current.uri, sequence) || undefined }
  }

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

  const partsState = usePartsState()
  const color = colorIdOf(t)
  const meta = cardMeta(t, kind, entries, date, { partsState })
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
      key={cardKey}
      className={s.card}
      layout={layout}
      color={color}
      icon={<TrackerGlyph tracker={t} kind={kind} size={22} />}
      name={nameOf(t)}
      offProfile={offProfile}
      inSpace={!!spaceOf(t)}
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
      position={flow.progress ? `Question ${flow.progress.current} of ${flow.progress.total}` : undefined}
      peekColor={peek}
      enter={came.current.enter}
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
    <>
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
    </>
  )
}

/** One row of the desktop queue (DD2 "Tonight"). */
function queueItem(x, current, occurrence, date, today, show, running) {
  const t = x.tracker
  const isCurrent = x.uri === current.uri
  const base = { id: x.uri, name: nameOf(t), color: colorIdOf(t), emoji: emojiFor(t) }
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
            // The bars are record numbers; a measured amount reads in the reader's unit.
            format={(v) => (kind === 'time' ? `${v}m` : (measuredFigure(tracker, v) ?? `${formatFixed(v, 6, { trim: true })}${unit ? ` ${unit}` : ''}`))}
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
    <aside className={s.side} aria-label={`About ${name}`} data-label={color}>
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
