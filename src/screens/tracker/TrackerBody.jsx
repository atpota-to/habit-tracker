// A tracker's body (P4.3; D6, the DD3 inspector): the month of days logged,
// where it is asked and who can see it, the part that fits what it tracks
// (a week in figures, today's sessions, the last workout, the record of a
// game, a project's steps) and its history. The page (Tracker.jsx) draws it
// under the coloured head; the board's inspector draws it compact under a
// light figure.
import { useState } from 'react'
import { Link } from 'react-router-dom'
import {
  Button,
  Checkbox,
  CheckboxList,
  ChipRadioGroup,
  HBar,
  IconButton,
  Icons,
  List,
  ListRow,
  MonthGrid,
  PrivacyNote,
  ProgressBar,
  Section,
} from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import {
  resolveTimerConflict,
  setClockCategory,
  toggleMilestone,
  useCheckinConfig,
  useClock,
  useTimerConflicts,
  useTrackers,
} from '../../state/trackerStore.js'
import { CHECKINS_PATH, checkinSetupPath, trackerSettingsPath } from '../../app/nav.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTrackerClock } from '../../hooks/useTrackerClock.js'
import { substrateOf } from '../../constants/kinds.js'
import { askedIn, goalRowWords, heroModel, monthModel, rowWords, shiftMonth, visibilityOf, weekStats } from '../../utils/trackerPage.js'
import { sessionsForDay, durationByCategory } from '../../utils/analytics.js'
import { formatDurationPadded } from '../../utils/duration.js'
import { dayKey, hhmm, isoToDate, shortDate, weekWindow } from '../../utils/dates.js'
import { bestByName, bestPerField, lastSession } from '../../utils/dataset.js'
import { matchRecord, recordLine } from '../../utils/game.js'
import { linkedNote, resolveMilestones } from '../../utils/project.js'
import { runOut } from '../../utils/goalText.js'
import History from './History.jsx'
import { colorOf } from './TrackerIcon.jsx'
import s from './Tracker.module.css'

const WEEKDAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const VIS_ICON = { public: Icons.globe, 'off-profile': Icons.eyeOff, space: Icons.lock }

/** The inspector's figure (DD3): "This week", "14.1 of 20 km", the bar, the note. */
export function TrackerFigure({ tracker, entries, now, ctx, liveSeconds }) {
  const h = heroModel(tracker, entries, { now, ctx, liveSeconds })
  return (
    <div className={s.fig} data-label={colorOf(tracker)}>
      {h.label && <span className={s.figLabel}>{h.label}</span>}
      {h.value != null && (
        <span className={s.figure}>
          {h.value}
          {h.unit && <span className={s.figUnit}>{h.unit}</span>}
        </span>
      )}
      {h.progress && <ProgressBar value={h.progress.value} max={h.progress.max} />}
      {h.note && <span className={s.figNote}>{h.note}</span>}
    </div>
  )
}

function MonthSection({ tracker, entries, now, compact, headingLevel }) {
  const [anchor, setAnchor] = useState(() => now)
  const m = monthModel(tracker, entries, anchor, now)
  const current = m.key === dayKey(now).slice(0, 7)
  const title = `${m.name}${m.year !== now.getFullYear() ? ` ${m.year}` : ''}`
  return (
    <Section
      title={title}
      meta={compact ? m.meta : undefined}
      headingLevel={headingLevel}
      action={
        <span className={s.headEnd}>
          {!compact && m.meta && <span className={s.sectionMeta}>{m.meta}</span>}
          {(m.hasPrev || !current) && (
            <span className={s.monthNav}>
              <IconButton
                variant="bare"
                label="Previous month"
                icon={<Icons.chevronLeft size={18} />}
                aria-disabled={!m.hasPrev || undefined}
                onClick={() => m.hasPrev && setAnchor(shiftMonth(m.key, -1))}
              />
              <IconButton
                variant="bare"
                label="Next month"
                icon={<Icons.chevronRight size={18} />}
                aria-disabled={!m.hasNext || undefined}
                onClick={() => m.hasNext && setAnchor(shiftMonth(m.key, 1))}
              />
            </span>
          )}
        </span>
      }
    >
      <div data-label={colorOf(tracker)}>
        <MonthGrid
          days={m.days}
          startWeekday={m.startWeekday}
          done={m.done}
          today={m.today}
          weekdays={WEEKDAYS}
          size={compact ? 'sm' : 'md'}
          monthName={title}
        />
      </div>
    </Section>
  )
}

function AboutRows({ tracker, editable }) {
  const config = useCheckinConfig()
  const asked = askedIn(tracker, config?.value?.checkins || [])
  const goal = goalRowWords(tracker)
  const vis = visibilityOf(tracker)
  const VisIcon = VIS_ICON[vis.kind]
  const link = (href) => (editable ? { href, linkAs: Link } : {})
  const due = substrateOf(tracker) === 'project' && tracker.value?.targetDate
  return (
    <>
      <List label="About this tracker">
        <ListRow
          size="md"
          title="Asked in"
          value={asked.words}
          {...link(asked.href ? checkinSetupPath(asked.href) : CHECKINS_PATH)}
        />
        {goal != null && <ListRow size="md" title="Goal" value={goal} {...link(trackerSettingsPath(tracker.uri, 'goal'))} />}
        {due && (
          <ListRow
            size="md"
            title="Due"
            value={`${shortDate(isoToDate(tracker.value.targetDate))} · ${runOut(tracker.value.targetDate)}`}
            {...link(trackerSettingsPath(tracker.uri))}
          />
        )}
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
    </>
  )
}

function NumberWeek({ tracker, entries, now, headingLevel }) {
  const rows = weekStats(tracker, entries, now)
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

function TimeParts({ tracker, entries, now, headingLevel, compact }) {
  const conflicts = useTimerConflicts().filter((c) => c.trackerUri === tracker.uri)
  const { running } = useClock()
  const cats = tracker.value?.categories || []
  const mine = running && running.trackerUri === tracker.uri
  const today = sessionsForDay(entries, dayKey(now))
  const win = weekWindow(now, now)
  const week = entries.filter((e) => e.value?.date >= win.cols[0].key && e.value?.date <= win.cols[6].key)
  const split = durationByCategory(week).filter((g) => g.seconds > 0)
  return (
    <>
      {conflicts.map((c) => (
        <Section key={c.startedAt} title="Stopped twice" headingLevel={headingLevel}>
          <p className={s.note}>{`The session that started at ${hhmm(c.startedAt)} was stopped on two devices. Keep one stop:`}</p>
          <div className={s.copyRow}>
            {c.sessions.map((x) => (
              <Button
                key={x.rkey}
                variant="secondary"
                size="sm"
                onClick={() =>
                  resolveTimerConflict(
                    tracker.uri,
                    c.sessions.filter((y) => y.rkey !== x.rkey).map((y) => y.rkey),
                  )
                }
              >
                {`Keep ${hhmm(x.endedAt)}, ${formatDurationPadded(x.seconds)}`}
              </Button>
            ))}
          </div>
        </Section>
      ))}
      {mine && cats.length > 0 && (
        // The running session's category, changeable while it runs (it syncs with the clock).
        <Section title="Running now" headingLevel={headingLevel}>
          <ChipRadioGroup
            legend={`Category of the running ${tracker.value?.name || ''} session`.replace(/\s+/g, ' ')}
            hideLegend
            value={running.category || ''}
            onChange={(c) => setClockCategory(c || null)}
            options={[...cats.map((c) => ({ value: c, label: c })), { value: '', label: 'No category' }]}
          />
        </Section>
      )}
      {split.length > 0 && (
        <Section title="This week by category" headingLevel={headingLevel}>
          <div className={s.hbar} data-label={colorOf(tracker)}>
            <HBar
              layout="rows"
              tone="surface"
              segments={split.map((g) => ({ label: g.label || 'No category', value: g.seconds, display: formatDurationPadded(g.seconds) }))}
            />
          </div>
        </Section>
      )}
      {!compact && (
        <Section title="Today" headingLevel={headingLevel}>
          {today.length ? (
            <List label="Today's sessions">
              {today.map((x) => (
                <ListRow
                  key={x.rkey || x.startedAt}
                  size="sm"
                  title={`${hhmm(x.startedAt)} to ${hhmm(x.endedAt)}`}
                  subtitle={[x.category, x.note].filter(Boolean).join(' · ') || undefined}
                  value={formatDurationPadded(x.seconds)}
                />
              ))}
            </List>
          ) : (
            <p className={s.note}>No sessions yet today.</p>
          )}
        </Section>
      )}
    </>
  )
}

function DatasetParts({ tracker, entries, headingLevel }) {
  const fields = tracker.value?.fields || []
  const last = lastSession(entries)
  const best = bestByName(fields, entries)
  const bests = best.length ? best : bestPerField(fields, entries)
  if (!last.rows.length) return null
  return (
    <>
      <Section title="Last session" meta={shortDate(last.date)} headingLevel={headingLevel}>
        <List label="The last session's rows">
          {last.rows.map((e) => (
            <ListRow key={e.rkey} size="sm" title={rowWords(fields, e)} />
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

function GameRecord({ tracker, entries, headingLevel }) {
  const r = matchRecord(tracker, entries)
  if (!r.played) return null
  const rows = [
    { label: 'Played', value: String(r.played) },
    { label: r.draws ? 'Won, lost, drew' : 'Won, lost', value: recordLine(r.wins, r.losses, r.draws) },
  ]
  if (r.winPct != null) rows.push({ label: 'Won', value: `${r.winPct}%` })
  if (r.bestText) rows.push({ label: 'Best', value: r.bestText })
  return (
    <Section title="Record" headingLevel={headingLevel}>
      <List label="The record so far">
        {rows.map((x) => (
          <ListRow key={x.label} size="sm" title={x.label} value={x.value} />
        ))}
      </List>
    </Section>
  )
}

function ProjectSteps({ tracker, ctx, headingLevel, editable }) {
  const rows = resolveMilestones(tracker, ctx.trackers, ctx.entriesByTracker).sort((a, b) => (a.order ?? 0) - (b.order ?? 0))
  const done = rows.filter((m) => m.done).length
  return (
    <Section title="Steps" meta={rows.length ? `${done} of ${rows.length}` : undefined} headingLevel={headingLevel}>
      {rows.length ? (
        <CheckboxList legend="Steps" hideLegend>
          {rows.map((m) => (
            <Checkbox
              key={m.id}
              row
              label={m.title || 'A step'}
              description={m.linked ? linkedNote(m, ctx.trackers) : m.dueDate ? `Due ${shortDate(isoToDate(m.dueDate))}` : undefined}
              checked={!!m.done}
              disabled={m.linked || !editable || !!tracker.value?.archivedAt}
              onChange={() => toggleMilestone(tracker, m.id)}
            />
          ))}
        </CheckboxList>
      ) : (
        <p className={s.note}>No steps yet. Add them in settings.</p>
      )}
    </Section>
  )
}

/**
 * @param {{ tracker, compact?: boolean, headingLevel?: 2|3, editable?: boolean, history?: boolean }} props
 *   `compact` is the inspector; `history` false leaves the history to the
 *   caller (the page puts it in a rail on desktop).
 */
export default function TrackerBody({ tracker, compact = false, headingLevel = 2, editable = true, history = true }) {
  const store = useTrackers()
  const now = useMinute()
  const { liveFor } = useTrackerClock()
  const entries = store.entriesByTracker[tracker.uri] || []
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker }
  const substrate = substrateOf(tracker)
  const props = { tracker, entries, now, headingLevel, compact }
  return (
    <div className={[s.mainCol, compact && s.compact].filter(Boolean).join(' ')}>
      {compact && <TrackerFigure tracker={tracker} entries={entries} now={now} ctx={ctx} liveSeconds={liveFor(tracker.uri)} />}
      {substrate !== 'project' && <MonthSection {...props} />}
      <AboutRows tracker={tracker} editable={editable} />
      {substrate === 'number' && !compact && <NumberWeek {...props} />}
      {substrate === 'time' && <TimeParts {...props} />}
      {substrate === 'dataset' && !compact && <DatasetParts {...props} />}
      {substrate === 'game' && <GameRecord {...props} />}
      {substrate === 'project' && <ProjectSteps tracker={tracker} ctx={ctx} headingLevel={headingLevel} editable={editable} />}
      {history && substrate !== 'project' && <History tracker={tracker} entries={entries} now={now} compact={compact} headingLevel={headingLevel} />}
    </div>
  )
}

/** The history for the page's rail on desktop (the page passes history={false} to the body). */
export function TrackerHistorySection({ tracker }) {
  const store = useTrackers()
  const now = useMinute()
  if (substrateOf(tracker) === 'project') return null
  return <History tracker={tracker} entries={store.entriesByTracker[tracker.uri] || []} now={now} />
}

