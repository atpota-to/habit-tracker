// A tracker's body (P4.3; D6, the DD3 inspector): its metrics (P8.2, D-26),
// the month of days logged, where it is asked and who can see it, the part
// that fits what it tracks (a week in figures, today's sessions, a form's
// last session, a workout's best (WorkoutParts, P8.5), the record of a game,
// a project's steps) and its history. The page (Tracker.jsx) draws it under
// the coloured head; the board's inspector draws it compact under a light
// figure. A metric tile that prints what the head prints is left out, and
// the month's total and the week's figures a tile prints yield to it (one
// fact, one place: metricTiles, metricYields); a tracker with no metrics
// draws exactly as before. A
// metric reading a private column (P8.3, D-26) waits, its figure a block,
// until this session has read the private parts (state.partsAt) or the rows
// already carry them (the snapshot's), so it never says "Nothing this week"
// meanwhile (architecture rule 9); where the parts can't be read on this
// device, it says so in the input lock's words instead of waiting for ever
// (hooks/usePrivateInputLocks.js#usePrivatePartsHold).
//
// A goal with a date or checkpoints (D-30, P9.2) says its pace and where
// each checkpoint stands after the metric tiles (GoalPlan).
//
// A workout with routes on (P8.6, D-28) draws its newest route first, under
// the head, with no heading of its own (RouteHead): a private one once the
// parts are read, a block of the same size while they load. A workout
// without a route draws exactly as before; the inspector draws none.
import { useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  DayBoxes,
  IconButton,
  Icons,
  List,
  ListRow,
  Loading,
  MonthGrid,
  MonthHeat,
  PrivacyNote,
  ProgressBar,
  Section,
  Skeleton,
} from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { setGoal, trackerByUri, useCheckinConfig, useClock, usePartsState, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useBooksUnderWay } from '../../state/libraryStore.js'
import { CHECKINS_PATH, checkinSetupPath, trackerSettingsPath } from '../../app/nav.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import { useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { substrateOf } from '../../constants/kinds.js'
import {
  askedIn,
  figureSpec,
  formBests,
  goalPlanSections,
  planFigureSpec,
  goalRowWords,
  heroModel,
  latestRoute,
  metricTiles,
  metricYields,
  monthModel,
  rowWords,
  shiftMonth,
  startAgainWrite,
  visibilityOf,
  weekStats,
} from '../../utils/trackerPage.js'
import { metricsOf } from '../../utils/trackerMetrics.js'
import { isWorkout } from '../../utils/workout.js'
import { metricReadsPrivate } from '../../utils/fieldPrivacy.js'
import { usePrivatePartsHold, useRouteHold } from '../../hooks/usePrivateInputLocks.js'
import { dayKey, shortDate } from '../../utils/dates.js'
import { lastSession } from '../../utils/dataset.js'
import { finishByWords } from '../../utils/projectSteps.js'
import { goalPartsHold } from '../../utils/project.js'
import { columnPrivacyNote } from '../../utils/trackerPageLog.js'
import { hasConnection } from '../../utils/connection.js'
import { sourceOf } from '../../utils/connectionForm.js'
import { libraryApp, libraryOf } from '../../utils/library.js'
import LibraryParts from '../library/LibraryParts.jsx'
import History from './History.jsx'
import TimeParts, { TimeTop } from './time/TimeParts.jsx'
import GameParts, { GameTop } from './game/GameParts.jsx'
import ProjectSteps from './project/ProjectSteps.jsx'
import MetricTiles from './MetricTiles.jsx'
import WorkoutParts from './WorkoutParts.jsx'
import RouteFigure from '../shared/RouteFigure.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { WEEKDAY_NAMES, dayInWords, monthShades } from '../../utils/trend.js'
import { TrendsSection, WeekdaysSection, useTrends } from './Trends.jsx'
import t from './Trends.module.css'
import s from './Tracker.module.css'

const WEEKDAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const NO_ROWS = Object.freeze([])
const NO_TILES = Object.freeze([])
const VIS_ICON = { public: Icons.globe, 'off-profile': Icons.eyeOff, space: Icons.lock }

/** The inspector's figure (DD3): "This week", "14.1 of 20 km", the bar, the note. */
export function TrackerFigure({ tracker, entries, now, ctx, liveSeconds }) {
  const h = heroModel(tracker, entries, { now, ctx, liveSeconds })
  return (
    <div className={s.fig} data-label={colorIdOf(tracker)}>
      {h.label && <span className={s.figLabel}>{h.label}</span>}
      {h.value != null && (
        <span className={s.figure}>
          {h.value}
          {h.unit && <span className={s.figUnit}>{h.unit}</span>}
        </span>
      )}
      {h.progress && <ProgressBar value={h.progress.value} max={h.progress.max} mark={h.progress.mark} partial={h.progress.partial} />}
      {h.slots && <DayBoxes days={h.slots.days} columns={h.slots.columns} decorative />}
      {h.note && <span className={s.figNote}>{h.note}</span>}
    </div>
  )
}

/**
 * A month of the tracker. With `basis` (the page, once its trend is known:
 * Trends.jsx#useTrends) the days are shaded by how much each held
 * (ui/charts/MonthHeat over utils/trend.js#monthShades), the heading's total
 * gives way to the day under the pointer or the keys ("Sun 11 Oct · 7.8
 * km"), and a legend names the ramp's ends; a yes/no, whose days are done or
 * not, the inspector (`compact`) and a trend still waiting for its private
 * parts keep MonthGrid's done days. `viewer`: someone else's page.
 */
export function MonthSection({ tracker, entries, now, compact, headingLevel, withoutTotal = false, ctx, basis = null, viewer = false }) {
  const [anchor, setAnchor] = useState(() => now)
  const [picked, setPicked] = useState(null)
  const reader = useReader()
  // Only the month a tile reads (this one) leaves its total to the tile.
  const thisMonth = dayKey(anchor).slice(0, 7) === dayKey(now).slice(0, 7)
  const m = monthModel(tracker, entries, anchor, now, { withoutTotal: withoutTotal && thisMonth, ctx })
  const current = m.key === dayKey(now).slice(0, 7)
  const title = `${m.name}${m.year !== now.getFullYear() ? ` ${m.year}` : ''}`
  const heat = useMemo(
    () => (basis && !compact ? monthShades(tracker, entries, m.key, { viewer, basis }) : null),
    // `reader`: whose units the days' figures read in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [basis, compact, tracker, entries, m.key, viewer, reader],
  )
  const dayDate = (d) => new Date(m.year, Number(m.key.slice(5, 7)) - 1, d)
  // A day ahead has nothing to say; one with nothing says so.
  const ahead = (d) => m.today === 0 || (m.today != null && d > m.today)
  const dayText = (d) => heat?.texts[d - 1] || (ahead(d) ? '' : 'Nothing')
  const pickedWords = heat && picked ? [dayInWords(dayDate(picked), now), dayText(picked)].filter(Boolean).join(' · ') : ''
  const meta = pickedWords || m.meta
  const move = (next) => {
    setPicked(null)
    setAnchor(next)
  }
  return (
    <Section
      title={title}
      meta={compact ? m.meta : undefined}
      headingLevel={headingLevel}
      action={
        <span className={s.headEnd}>
          {!compact && meta && <span className={s.sectionMeta}>{meta}</span>}
          {(m.hasPrev || !current) && (
            <span className={s.monthNav}>
              <IconButton
                variant="bare"
                label="Previous month"
                icon={<Icons.chevronLeft size={18} />}
                aria-disabled={!m.hasPrev || undefined}
                onClick={() => m.hasPrev && move(shiftMonth(m.key, -1))}
              />
              <IconButton
                variant="bare"
                label="Next month"
                icon={<Icons.chevronRight size={18} />}
                aria-disabled={!m.hasNext || undefined}
                onClick={() => m.hasNext && move(shiftMonth(m.key, 1))}
              />
            </span>
          )}
        </span>
      }
    >
      <div data-label={colorIdOf(tracker)} className={heat ? t.heat : undefined}>
        {heat ? (
          <>
            <MonthHeat
              days={m.days}
              startWeekday={m.startWeekday}
              shades={heat.shades}
              steps={heat.steps}
              today={m.today}
              weekdays={WEEKDAYS}
              picked={picked}
              onPick={setPicked}
              dayLabel={(d) => `${WEEKDAY_NAMES[(dayDate(d).getDay() + 6) % 7]} ${d} ${m.name}${dayText(d) ? `: ${dayText(d)}` : ''}`}
              label={title}
              drawKey={m.key}
            />
            <p className={t.legend} aria-hidden="true">
              {heat.legend[0]}
              <span className={t.ramp} data-steps={heat.steps}>
                {Array.from({ length: heat.steps }, (_, i) => (
                  <span key={i} />
                ))}
              </span>
              {heat.legend[1]}
            </p>
          </>
        ) : (
          <MonthGrid
            days={m.days}
            startWeekday={m.startWeekday}
            done={m.done}
            today={m.today}
            weekdays={WEEKDAYS}
            size={compact ? 'sm' : 'md'}
            monthName={title}
          />
        )}
      </div>
    </Section>
  )
}

/**
 * A goal's pace and checkpoints (D-30, P9.2): Pace (a goal with a date: the
 * pace as a line where the head doesn't say it, At this rate, To get there,
 * Reached) and Checkpoints (a row each, and how it stands). Nothing while
 * the goal reads a private column whose parts aren't read here yet, nor
 * for a goal with neither.
 *
 * Where it can be edited: Start again on Pace once the date has gone by or
 * a total is met early (the same plan from today, its dates said beside
 * it, with Undo), and Add on
 * Checkpoints once none is still ahead (Add a checkpoint on Pace when there
 * are none), opening the goal's settings with a new checkpoint ready.
 */
function GoalPlan({ tracker, entries, now, headingLevel, compact, partsState, editable }) {
  const held = goalPartsHold(tracker, entries, partsState)
  const reader = useReader()
  const sections = useMemo(() => (held ? null : goalPlanSections(tracker, entries, { now })), [held, tracker, entries, now, reader]) // eslint-disable-line react-hooks/exhaustive-deps
  if (!sections) return null
  const { pace, checkpoints, restart, addNext } = sections
  const size = compact ? 'sm' : 'md'
  const add = `${trackerSettingsPath(tracker.uri, 'goal')}?add=checkpoint`
  const startAgain = () => {
    const before = tracker.value?.goal
    const next = startAgainWrite(tracker, now)
    if (!next) return
    setGoal(tracker, next.goal)
    pushToast(next.said, 'info', 6000, {
      label: 'Undo',
      onAction: () => setGoal(currentTrackerOf(tracker), before),
    })
  }
  let paceAction
  if (editable && restart) paceAction = { label: 'Start again', onClick: startAgain }
  else if (editable && addNext && !checkpoints) paceAction = { label: 'Add a checkpoint', href: add, linkAs: Link }
  const cpAction = editable && addNext ? { label: 'Add', href: add, linkAs: Link } : undefined
  return (
    <>
      {pace && (
        <Section title="Pace" meta={pace.meta || undefined} headingLevel={headingLevel} action={paceAction}>
          {pace.line && <p className={s.note}>{pace.line}</p>}
          {pace.again && <p className={s.note}>{pace.again}</p>}
          {pace.rows.length > 0 && (
            <List label="The pace toward the goal">
              {pace.rows.map((r) => (
                <ListRow key={r.title} size={size} title={r.title} value={r.value} />
              ))}
            </List>
          )}
        </Section>
      )}
      {checkpoints && (
        <Section
          title="Checkpoints"
          meta={checkpoints.meta || undefined}
          headingLevel={headingLevel}
          action={cpAction}
        >
          <List label="Checkpoints toward the goal">
            {checkpoints.rows.map((r, i) => (
              <ListRow key={i} size={r.subtitle ? 'auto' : size} title={r.title} subtitle={r.subtitle || undefined} value={r.value || undefined} />
            ))}
          </List>
        </Section>
      )}
    </>
  )
}

// The tracker as the store holds it now (an Undo after another edit).
const currentTrackerOf = (t) => trackerByUri(t.uri) || t

function AboutRows({ tracker, editable }) {
  const config = useCheckinConfig()
  const asked = askedIn(tracker, config?.value?.checkins || [])
  const goal = goalRowWords(tracker)
  const vis = visibilityOf(tracker)
  const VisIcon = VIS_ICON[vis.kind]
  // A form's own column visibility (P8.3): which columns aren't as visible
  // as the tracker, said once under the list; null for every other tracker.
  const cols = columnPrivacyNote(tracker)
  const link = (href) => (editable ? { href, linkAs: Link } : {})
  // A project's finish-by date, set or not, opens the settings where it is set.
  const finishBy = substrateOf(tracker) === 'project' ? finishByWords(tracker) : null
  return (
    <>
      <List label="About this tracker">
        {/* One that logs itself is never asked, nor one in a space outside a private check-in: no row, and no way to check-ins (the foot or the space line says why). */}
        {!asked.never && (
          <ListRow
            size="md"
            title="Asked in"
            value={asked.words}
            {...link(asked.href ? checkinSetupPath(asked.href) : CHECKINS_PATH)}
          />
        )}
        {goal != null && <ListRow size="md" title="Goal" value={goal} {...link(trackerSettingsPath(tracker.uri, 'goal'))} />}
        {finishBy && (finishBy.set || editable) && (
          <ListRow size="md" title="Finish by" value={finishBy.value} {...link(trackerSettingsPath(tracker.uri, 'input'))} />
        )}
        {hasConnection(tracker) &&
          (libraryOf(tracker) ? (
            <ListRow size="md" title="Kept in" value={libraryApp(tracker)} {...link(trackerSettingsPath(tracker.uri, 'connection'))} />
          ) : (
            <ListRow size="md" title="Counts" value={sourceOf(tracker.value.connection).name} {...link(trackerSettingsPath(tracker.uri, 'connection'))} />
          ))}
        <ListRow
          size="md"
          title="Who can see it"
          value={
            <span className={s.valueIcon}>
              <VisIcon size={16} />
              {vis.word}
            </span>
          }
          {...link(trackerSettingsPath(tracker.uri, 'sharing'))}
        />
      </List>
      {vis.kind === 'space' && (
        // "A private space" always comes with the not-encrypted sentence (spec §7, D-8).
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
          {`Only the space's members can ask for ${tracker.value?.name || 'this tracker'}.`}
        </PrivacyNote>
      )}
      {cols && (
        <PrivacyNote kind={cols.kind} notEncrypted={cols.kind === 'space' ? SPACE_COPY.notEncrypted : undefined} className={s.note}>
          {cols.text}
        </PrivacyNote>
      )}
    </>
  )
}

function NumberWeek({ tracker, entries, now, headingLevel, without = NO_ROWS }) {
  // The rows a metric tile already prints go (metricYields' weekRows).
  const rows = weekStats(tracker, entries, now).filter((r) => !without.includes(r.label))
  if (!rows.length) return null
  return (
    <Section title="This week" headingLevel={headingLevel}>
      <List label="This week in figures">
        {rows.map((r) => (
          <ListRow key={r.label} size="sm" title={r.label} value={r.value} />
        ))}
      </List>
    </Section>
  )
}

// The route's box on the page: RouteFigure's lg height (ui/charts/RouteLine).
const ROUTE_HEIGHT = 180

/**
 * A workout's newest route under its head (latestRoute: the owner's, a
 * private one from its part). While the private parts load and the tracker
 * has an imported row (imports are the only rows that carry a route), a
 * block of the same box holds its place (rule 9); where they can't be read
 * here nothing is drawn (settings and the import sheet say why).
 */
function RouteHead({ tracker, entries, now }) {
  const hold = useRouteHold(tracker, entries)
  const waits = hold === 'loading' && entries.some((e) => e?.value?.auto)
  const reader = useReader()
  const route = useMemo(() => (waits ? null : latestRoute(tracker, entries, { now })), [waits, tracker, entries, now, reader]) // eslint-disable-line react-hooks/exhaustive-deps
  if (waits) {
    return (
      <Loading label="Loading the route">
        <Skeleton height={ROUTE_HEIGHT} radius="var(--r-card)" />
      </Loading>
    )
  }
  if (!route) return null
  return <RouteFigure size="lg" tone="surface" tracker={tracker} polyline={route.polyline} label={route.label} className={s.pageRoute} />
}

function DatasetParts({ tracker, entries, headingLevel, tiles }) {
  const fields = tracker.value?.fields || []
  const last = lastSession(entries)
  // The tracker goes along so a measured column reads in the reader's units.
  // Best by name, else by column, less a column's line a tile prints (formBests).
  const bests = formBests(tracker, entries, tiles)
  if (!last.rows.length) return null
  return (
    <>
      <Section title="Last session" meta={shortDate(last.date)} headingLevel={headingLevel}>
        <List label="The last session's rows">
          {last.rows.map((e) => (
            <ListRow key={e.rkey} size="sm" title={rowWords(fields, e, tracker)} />
          ))}
        </List>
      </Section>
      {bests.length > 0 && (
        <Section title="Best" headingLevel={headingLevel}>
          <List label="Best so far">
            {bests.map((b) => (
              <ListRow key={b} size="sm" title={b} />
            ))}
          </List>
        </Section>
      )}
    </>
  )
}

/**
 * @param {{ tracker, compact?: boolean, headingLevel?: 2|3, editable?: boolean, history?: boolean, conflicts?: boolean }} props
 *   `compact` is the inspector; `history` false leaves the history to the
 *   caller (the page puts it in a rail on desktop); `conflicts` false leaves
 *   a time tracker's double stop to the caller (the desktop page draws it
 *   above its foot).
 */
export default function TrackerBody({ tracker, compact = false, headingLevel = 2, editable = true, history = true, conflicts = true }) {
  const store = useTrackers()
  const now = useMinute()
  const { running } = useClock()
  const entries = store.entriesByTracker[tracker.uri] || []
  const partsState = usePartsState()
  // The inspector's figure shows the books being read too (P10.4), from your shelf when it has been read.
  const underWay = useBooksUnderWay(compact && editable ? tracker : null, { load: false })
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState, underWay }
  const substrate = substrateOf(tracker)
  const workout = isWorkout(tracker)
  const library = !!libraryOf(tracker)
  const props = { tracker, entries, now, headingLevel, compact }
  // The running clock counts toward a time tracker's metrics, in its category.
  const liveSeconds = useLiveSeconds(tracker.uri)
  const live = running?.trackerUri === tracker.uri ? { seconds: liveSeconds, category: running.category ?? null } : null
  const liveCategory = live?.category
  // The private parts aren't read yet (none this session, and no row holds
  // one): 'loading', or 'unavailable' where they can't be read here.
  const partsHold = usePrivatePartsHold(tracker, entries)
  const readsPrivate = partsHold ? (m) => metricReadsPrivate(tracker, m) : null
  const reader = useReader()
  const tiles = useMemo(
    () =>
      metricsOf(tracker).length
        ? metricTiles(tracker, entries, {
            now,
            live,
            // The head's figure, and the goal's where Pace or Checkpoints prints it.
            skip: [figureSpec(tracker, entries, { now, where: 'head', liveSeconds, ctx }), planFigureSpec(tracker)],
            wait: partsHold === 'loading' ? readsPrivate : null,
            unavailable: partsHold === 'unavailable' ? readsPrivate : null,
          })
        : NO_TILES,
    // `live` stands for liveSeconds and its category; `reader`: whose units the figures read in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [tracker, entries, now, liveSeconds, liveCategory, partsHold, reader],
  )
  const yields = metricYields(tracker, tiles)
  // The trends (D-51): the page's, never the inspector's. Books and Films read another app's records.
  const trends = useTrends(tracker, entries, { now, hold: partsHold, off: compact || library || substrate === 'project' })
  return (
    <div className={[s.mainCol, compact && s.compact].filter(Boolean).join(' ')} data-sections={compact ? 'quiet' : undefined}>
      {compact && <TrackerFigure tracker={tracker} entries={entries} now={now} ctx={ctx} liveSeconds={liveSeconds} />}
      {/* What is happening now comes first: a double stop or the running clock, the match in play, a project's steps. */}
      {substrate === 'time' && <TimeTop tracker={tracker} headingLevel={headingLevel} compact={compact} conflicts={conflicts} />}
      {substrate === 'game' && <GameTop tracker={tracker} headingLevel={headingLevel} compact={compact} />}
      {substrate === 'project' && <ProjectSteps key={tracker.uri} tracker={tracker} ctx={ctx} headingLevel={headingLevel} editable={editable} compact={compact} now={now} />}
      {workout && !compact && <RouteHead tracker={tracker} entries={entries} now={now} />}
      <MetricTiles tiles={tiles} tracker={tracker} compact={compact} />
      {substrate !== 'project' && <GoalPlan {...props} partsState={partsState} editable={editable} />}
      {/* Books and Films (D-31): the shelf or the diary is the page, read from the other app's records. */}
      {library && history && !compact && editable && <LibraryParts tracker={tracker} headingLevel={headingLevel} />}
      {!compact && <TrendsSection trends={trends} tracker={tracker} headingLevel={headingLevel} editable={editable} />}
      {substrate !== 'project' && !library && <MonthSection {...props} withoutTotal={yields.monthTotal} ctx={ctx} basis={trends.basis} />}
      {!compact && <WeekdaysSection trends={trends} tracker={tracker} headingLevel={headingLevel} />}
      <AboutRows tracker={tracker} editable={editable} />
      {substrate === 'number' && !compact && !library && <NumberWeek {...props} without={yields.weekRows} />}
      {substrate === 'time' && <TimeParts {...props} />}
      {substrate === 'dataset' && !compact && (workout ? <WorkoutParts {...props} tiles={tiles} ctx={ctx} /> : <DatasetParts {...props} tiles={tiles} />)}
      {substrate === 'game' && <GameParts {...props} />}
      {history && substrate !== 'project' && !library && <History tracker={tracker} entries={entries} now={now} compact={compact} headingLevel={headingLevel} />}
    </div>
  )
}

/** The history for the page's rail on desktop (the page passes history={false} to the body). */
export function TrackerHistorySection({ tracker }) {
  const store = useTrackers()
  const now = useMinute()
  if (substrateOf(tracker) === 'project') return null
  // Books and Films (D-31): the shelf or the diary takes the history's place.
  if (libraryOf(tracker)) return <LibraryParts tracker={tracker} />
  return <History tracker={tracker} entries={store.entriesByTracker[tracker.uri] || []} now={now} />
}

