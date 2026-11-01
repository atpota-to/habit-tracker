// A tracker's body (P4.3; D6, the DD3 inspector): the month of days logged,
// where it is asked and who can see it, the part that fits what it tracks
// (a week in figures, today's sessions, the last workout, the record of a
// game, a project's steps) and its history. The page (Tracker.jsx) draws it
// under the coloured head; the board's inspector draws it compact under a
// light figure.
import { useState } from 'react'
import { Link } from 'react-router-dom'
import {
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
import { spaceOf, useCheckinConfig, useConnectionNote, useTrackers } from '../../state/trackerStore.js'
import { groupRowFor, useSpaces } from '../../state/spaceStore.js'
import { groupKindOf } from '../../utils/spaceUri.js'
import { groupPrivacyLead, trackerVisibility } from '../../utils/spacesView.js'
import { CHECKINS_PATH, checkinSetupPath, trackerSettingsPath } from '../../app/nav.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useLiveSeconds, useTrackerClock } from '../../hooks/useTrackerClock.js'
import { substrateOf } from '../../constants/kinds.js'
import { askedIn, goalRowWords, heroModel, inSpace, monthModel, rowWords, shiftMonth, visibilityOf, weekStats } from '../../utils/trackerPage.js'
import { dayKey, shortDate } from '../../utils/dates.js'
import { bestByName, bestPerField, lastSession } from '../../utils/dataset.js'
import { finishByWords } from '../../utils/projectSteps.js'
import { hasConnection } from '../../utils/connection.js'
import { sourceOf } from '../../utils/connectionForm.js'
import { connectionNoteWords, notedHero } from './settings/connectionNote.js'
import History from './History.jsx'
import TimeParts, { TimeTop } from './time/TimeParts.jsx'
import GameParts, { GameTop } from './game/GameParts.jsx'
import ProjectSteps from './project/ProjectSteps.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import s from './Tracker.module.css'

const WEEKDAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const VIS_ICON = { public: Icons.globe, 'off-profile': Icons.eyeOff, space: Icons.lock }

/** The inspector's figure (DD3): "This week", "14.1 of 20 km", the bar, the note. */
export function TrackerFigure({ tracker, entries, now, ctx, liveSeconds }) {
  // A connection that isn't counting: no figure, its words (connectionNote.js#notedHero).
  const noted = connectionNoteWords(useConnectionNote(tracker.uri), tracker.value?.connection)
  const h = notedHero(heroModel(tracker, entries, { now, ctx, liveSeconds }), noted)
  return (
    <div className={s.fig} data-label={colorIdOf(tracker)}>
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
      <div data-label={colorIdOf(tracker)}>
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
  // The group it is in, as your list has it (a group host's says whether its admins opened it).
  const sp = useSpaces()
  const space = spaceOf(tracker)
  const group = groupKindOf(space) ? groupRowFor(space, sp) || { kind: groupKindOf(space) } : null
  // A connection that isn't counting is said once, by the head above these
  // rows (the page's hero, the inspector's figure: notedHero), never again
  // on the Counts row (spec §7, one fact, one place); its settings say why.
  const asked = askedIn(tracker, config?.value?.checkins || [])
  const goal = goalRowWords(tracker)
  // A group host's group its admins opened to anyone isn't private: the row says who can (the note keeps its lead).
  const vis = trackerVisibility(visibilityOf(tracker), group)
  const VisIcon = VIS_ICON[vis.kind]
  const link = (href) => (editable ? { href, linkAs: Link } : {})
  // A project's finish-by date, set or not, opens the settings where it is set.
  const finishBy = substrateOf(tracker) === 'project' ? finishByWords(tracker) : null
  return (
    <>
      <List label="About this tracker">
        {/* One that logs itself, or one in a space, can never be asked: no row, and no way to check-ins (the foot or the space line says why). */}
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
        {hasConnection(tracker) && (
          <ListRow
            size="md"
            title="Counts"
            value={sourceOf(tracker.value.connection.collection).name}
            {...link(trackerSettingsPath(tracker.uri, 'connection'))}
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
      {inSpace(tracker) && (
        // "A private space" always comes with the not-encrypted sentence (spec §7, D-8),
        // led by who can ask: you alone in your own space, else its group's kind (a group is never a "space").
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
          {group ? groupPrivacyLead(group) : `Only you can ask for ${tracker.value?.name || 'this tracker'}.`}
        </PrivacyNote>
      )}
    </>
  )
}

function NumberWeek({ tracker, entries, now, headingLevel }) {
  const rows = weekStats(tracker, entries, now)
  // A connection that isn't counting has no week to state ("0 artists",
  // "0 of 7" would read as fact, rule 9): the head and the Counts row say why.
  const noted = useConnectionNote(tracker.uri)
  if (!rows.length || noted) return null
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

// The inspector's figure with the running clock's seconds when the clock runs
// on this tracker. It is the one part of the body that ticks, so the rest
// renders when the clock starts or stops, not every second.
function LiveFigure({ tracker, entries, now, ctx }) {
  const { running } = useTrackerClock({ tick: false })
  const liveSeconds = useLiveSeconds(running, tracker.uri)
  return <TrackerFigure tracker={tracker} entries={entries} now={now} ctx={ctx} liveSeconds={liveSeconds} />
}

/**
 * @param {{ tracker, compact?: boolean, headingLevel?: 2|3, editable?: boolean, history?: boolean, conflicts?: boolean }} props
 *   `compact` is the inspector; `history` false leaves the history to the
 *   caller (the page puts it in a rail on desktop); `conflicts` false leaves
 *   a time tracker's double stop to the caller (the desktop page draws it
 *   above its foot).
 */
export default function TrackerBody({ tracker, compact = false, headingLevel = 2, editable = true, history = true, conflicts = true, locked = false }) {
  const store = useTrackers()
  const now = useMinute()
  const entries = store.entriesByTracker[tracker.uri] || []
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker }
  const substrate = substrateOf(tracker)
  const props = { tracker, entries, now, headingLevel, compact }
  return (
    <div className={[s.mainCol, compact && s.compact].filter(Boolean).join(' ')}>
      {compact && <LiveFigure tracker={tracker} entries={entries} now={now} ctx={ctx} />}
      {/* What is happening now comes first: a double stop or the running clock, the match in play, a project's steps. */}
      {substrate === 'time' && <TimeTop tracker={tracker} headingLevel={headingLevel} compact={compact} conflicts={conflicts} />}
      {substrate === 'game' && <GameTop tracker={tracker} headingLevel={headingLevel} compact={compact} />}
      {/* `locked`: its group is closed to you (the foot says so): its steps and history only read. */}
      {substrate === 'project' && <ProjectSteps tracker={tracker} ctx={ctx} headingLevel={headingLevel} editable={editable && !locked} compact={compact} now={now} />}
      {substrate !== 'project' && <MonthSection {...props} />}
      <AboutRows tracker={tracker} editable={editable} />
      {substrate === 'number' && !compact && <NumberWeek {...props} />}
      {substrate === 'time' && <TimeParts {...props} />}
      {substrate === 'dataset' && !compact && <DatasetParts {...props} />}
      {substrate === 'game' && <GameParts {...props} />}
      {history && substrate !== 'project' && <History tracker={tracker} entries={entries} now={now} compact={compact} headingLevel={headingLevel} editable={!locked} />}
    </div>
  )
}

/** The history for the page's rail on desktop (the page passes history={false} to the body). */
export function TrackerHistorySection({ tracker, locked = false }) {
  const store = useTrackers()
  const now = useMinute()
  if (substrateOf(tracker) === 'project') return null
  return <History tracker={tracker} entries={store.entriesByTracker[tracker.uri] || []} now={now} editable={!locked} />
}

