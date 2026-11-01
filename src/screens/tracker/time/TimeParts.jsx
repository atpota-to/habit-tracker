// A time tracker's page parts (P6.4; data-map §6.6):
//
//   TimeTop    under the head, before the month: a double stop to resolve
//              (ReconcileCard: pick the official stop), the clock running
//              here ("Running now", the elapsed time ticking, Discard with
//              Undo), or a word that another tracker's clock is running.
//   TimeParts  after the rows: this week by category (the running session
//              counted as it runs) and today's sessions, each with Edit (the
//              log sheet on that session) and Delete (with Undo).
//
// The foot (TimeFoot) holds the category, Start or Stop, and Add past.
import { useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, HBar, Icons, List, ListRow, Menu, Section } from '../../../ui'
import { cancelClock, deleteTimeEntry, entriesFor, isLocalClock, restoreClock, restoreEntry, useTimerConflicts, useTrackers } from '../../../state/trackerStore.js'
import { pushToast } from '../../../state/toastStore.js'
import { trackerPath } from '../../../app/nav.js'
import { useLiveSeconds, useTrackerClock } from '../../../hooks/useTrackerClock.js'
import { deleteEntry } from '../../../utils/entryActions.js'
import { formatDurationPadded } from '../../../utils/duration.js'
import { clockModel, liveConflicts, todaySessions, weekByCategory } from '../../../utils/timeTracking.js'
import { formatElapsed } from '../../../ui'
import { editEntry } from '../History.jsx'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import ReconcileCard from './ReconcileCard.jsx'
import { closedLockOf } from '../../../utils/spacesView.js'
import t from './Time.module.css'
import s from '../Tracker.module.css'

const ACTIONS = { deleteTimeEntry, restoreEntry }

/** "1 hour 6 minutes", for the timer's name. */
function spoken(seconds) {
  const h = Math.floor(seconds / 3600)
  const m = Math.floor((seconds % 3600) / 60)
  const part = (n, w) => (n ? `${n} ${w}${n === 1 ? '' : 's'}` : null)
  return [part(h, 'hour'), part(m, 'minute')].filter(Boolean).join(' ') || 'under a minute'
}

/** After the section that held focus goes: the foot's Start, else the page. */
export function focusTimeFoot() {
  requestAnimationFrame(() => {
    const next = document.querySelector('main [data-time-foot] [data-primary]')
    if (next) next.focus()
    else document.getElementById('main')?.focus({ preventScroll: true })
  })
}

function RunningHere({ tracker, clock, running, headingLevel, compact }) {
  const [busy, setBusy] = useState(false)
  const locked = !!closedLockOf(tracker)
  // A clock on a tracker kept in a space stays on this device (it never syncs; the store's leak rule).
  const local = isLocalClock(running)
  const discard = async () => {
    if (busy) return
    setBusy(true)
    const kept = { ...running }
    try {
      await cancelClock()
      pushToast(`Discarded the ${formatDurationPadded(clock.seconds)} session`, 'info', 6000, {
        label: 'Undo',
        onAction: () => restoreClock(kept),
      })
      // Discard goes with its section: Start in the foot is the next thing to do.
      focusTimeFoot()
    } finally {
      setBusy(false)
    }
  }
  return (
    <Section title="Running now" headingLevel={headingLevel} meta={compact ? undefined : clock.since ? `Since ${clock.since}` : undefined}>
      <div className={[t.running, compact && t.runningCompact].filter(Boolean).join(' ')} data-label={colorIdOf(tracker)}>
        <span className={t.dot} aria-hidden="true" />
        <span className={t.elapsedBlock}>
          <span className={t.elapsed} role="timer" aria-live="off" aria-label={`${clock.name}, running for ${spoken(clock.seconds)}`}>
            <span aria-hidden="true">{formatElapsed(clock.seconds)}</span>
          </span>
          <span className={t.runningLine}>
            {[clock.category || 'No category', compact && clock.since ? `since ${clock.since}` : null, local ? 'only on this device' : null].filter(Boolean).join(' · ')}
          </span>
        </span>
        {/* Its group closed to you: Stop in the foot still ends it (the session stays on this
            device), but nothing here throws it away, and its Undo couldn't put it back. */}
        {!compact && !locked && (
          <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={discard} busy={busy} busyLabel="Discarding" aria-label={`Discard the running ${clock.name} session`}>
            Discard
          </Button>
        )}
      </div>
    </Section>
  )
}

/**
 * A tracker's double stops, read from its sessions as they are now (a
 * session deleted from Today leaves the card, or ends it), among the ones
 * the store flagged.
 */
function useTrackerConflicts(tracker) {
  const stored = useTimerConflicts()
  const { entriesByTracker } = useTrackers()
  return liveConflicts(stored, tracker.uri, entriesByTracker[tracker.uri] || [])
}

/** A double stop's cards on their own: the desktop page draws them above its foot. */
export function TimeConflicts({ tracker, headingLevel = 2 }) {
  const conflicts = useTrackerConflicts(tracker)
  const ref = useRef(null)
  if (!conflicts.length) return null
  return (
    <div className={t.top} ref={ref}>
      {conflicts.map((c) => (
        <ReconcileCard key={c.startedAt} tracker={tracker} conflict={c} headingLevel={headingLevel} containerRef={ref} />
      ))}
    </div>
  )
}

/**
 * Under the head: a double stop to resolve, the clock running here, or a
 * word about one running elsewhere. `conflicts` false leaves the double stop
 * to the caller (TimeConflicts, above the desktop foot).
 */
export function TimeTop({ tracker, headingLevel = 2, compact = false, conflicts: withConflicts = true }) {
  const found = useTrackerConflicts(tracker)
  const conflicts = withConflicts ? found : []
  const { running } = useTrackerClock()
  const { trackers } = useTrackers()
  const clock = clockModel(running, trackers, { trackerUri: tracker.uri })
  const ref = useRef(null)
  if (!conflicts.length && !clock) return null
  return (
    <div className={t.top} ref={ref}>
      {conflicts.map((c) => (
        <ReconcileCard key={c.startedAt} tracker={tracker} conflict={c} headingLevel={headingLevel} compact={compact} containerRef={ref} />
      ))}
      {clock?.mine && <RunningHere tracker={tracker} clock={clock} running={running} headingLevel={headingLevel} compact={compact} />}
      {clock && !clock.mine && clock.known && !tracker.value?.archivedAt && (
        <p className={t.elsewhere}>
          <Link to={trackerPath(clock.uri)} className={t.elsewhereLink}>
            {clock.name}
          </Link>
          {` is running (${formatDurationPadded(clock.seconds)}). Starting ${tracker.value?.name || 'this one'} stops it and logs it.`}
        </p>
      )}
    </div>
  )
}

/** After the rows: this week by category, and today's sessions. */
export default function TimeParts({ tracker, entries, now, headingLevel = 2, compact = false }) {
  const { running } = useTrackerClock({ tick: false })
  // Ticks only while the clock runs on this tracker, the one time the split
  // counts a running share (liveSeconds changes each second); a clock on
  // another tracker leaves these parts still.
  const liveSeconds = useLiveSeconds(running, tracker.uri)
  const listRef = useRef(null)
  const split = weekByCategory(entries, now, { running, trackerUri: tracker.uri, nowMs: Date.now() })
  const today = todaySessions(entries, now)
  void liveSeconds

  const remove = async (row, index) => {
    const list = listRef.current
    const toast = (...args) => {
      if (entriesFor(tracker.uri).some((e) => e.rkey === row.rkey)) return
      pushToast(...args)
    }
    await deleteEntry(tracker, row.entry, { actions: ACTIONS, toast })
    requestAnimationFrame(() => {
      const rows = list?.isConnected ? list.querySelectorAll('ul > li') : []
      const next = rows[index] || rows[index - 1]
      const button = next?.querySelector('button[aria-haspopup="menu"]')
      if (button) button.focus()
      else list?.closest('section')?.querySelector('h2, h3')?.focus?.()
    })
  }

  return (
    <>
      {split.length > 0 && (
        <Section title="This week by category" headingLevel={headingLevel}>
          <div className={s.hbar} data-label={colorIdOf(tracker)}>
            <HBar layout="rows" tone="surface" segments={split.map((g) => ({ label: g.label, value: g.seconds, display: g.display }))} />
          </div>
        </Section>
      )}
      {!compact && (
        <Section title="Today" headingLevel={headingLevel} meta={today.length ? formatDurationPadded(today.reduce((n, x) => n + x.seconds, 0)) : undefined}>
          {today.length ? (
            <div ref={listRef}>
            <List label="Today's sessions">
              {today.map((x, i) => (
                <ListRow
                  key={x.id}
                  size="sm"
                  title={x.title}
                  subtitle={x.subtitle}
                  value={x.value}
                  trailing={
                    // Archived, or its group closed to you: today's sessions only read, as History's do.
                    tracker.value?.archivedAt || closedLockOf(tracker) ? undefined : (
                      <Menu
                        label={`Change ${x.label}`}
                        items={[
                          { label: 'Edit', onSelect: () => editEntry(tracker, x.entry) },
                          { label: 'Delete', onSelect: () => remove(x, i) },
                        ]}
                      />
                    )
                  }
                />
              ))}
            </List>
            </div>
          ) : (
            <p className={s.note}>No sessions yet today.</p>
          )}
        </Section>
      )}
    </>
  )
}
