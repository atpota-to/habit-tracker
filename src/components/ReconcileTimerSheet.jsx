import { useEffect } from 'react'
import Sheet from './mt/Sheet.jsx'
import Btn from './mt/Btn.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Sw from './mt/Sw.jsx'
import { useTimerConflicts, resolveTimerConflict, trackerByUri } from '../state/trackerStore.js'
import { formatDuration } from '../utils/duration.js'
import { dayLabel, timeLabel } from '../utils/format.js'

/**
 * Two stops, one session — MULTITRACK §H ("Reconcile timer: two candidate
 * sessions as rows; Keep this one buttons").
 *
 * The running clock is a PDS singleton, so stopping it on two devices writes
 * two sessions sharing its exact `startedAt` with two different stop times.
 * This picks the official one; the rest are deleted. One conflict at a time,
 * read live from the store, so resolving the last one closes the sheet.
 */
export default function ReconcileTimerSheet({ open, onClose }) {
  const conflicts = useTimerConflicts()
  const conflict = conflicts[0] || null
  const tracker = conflict ? trackerByUri(conflict.trackerUri) : null

  useEffect(() => {
    if (open && conflicts.length === 0) onClose()
  }, [open, conflicts.length, onClose])

  const keep = async (keepRkey) => {
    const drop = conflict.sessions.filter((s) => s.rkey !== keepRkey).map((s) => s.rkey)
    await resolveTimerConflict(conflict.trackerUri, drop)
    // The effect above closes the sheet once the last conflict clears.
  }

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      title="Which stop time?"
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
    >
      {conflict ? (
        <>
          <Section label="The session">
            <Group>
              <Row
                k={
                  <span className="mt-flex mt-gap-2">
                    <Sw label={tracker} size="l" />
                    <span className="mt-ellipsis">{tracker?.value?.name || 'A time track'}</span>
                  </span>
                }
                v={`${dayLabel(conflict.startedAt.slice(0, 10))} · started ${timeLabel(conflict.startedAt)}`}
              />
            </Group>
          </Section>

          <p className="mt-copy mt-dim mt-mt-3">
            This session was stopped on two devices. Keep the stop time you mean — the other is deleted.
          </p>

          <Section label="The candidates">
            <Group>
              {conflict.sessions.map((s) => (
                <Row
                  key={s.rkey}
                  k={formatDuration(s.seconds)}
                  v={`stopped ${timeLabel(s.endedAt)}`}
                  t={
                    <Btn variant="line" size="s" onClick={() => keep(s.rkey)}>
                      Keep this one
                    </Btn>
                  }
                  ariaLabel={`Keep the ${formatDuration(s.seconds)} session that stopped at ${timeLabel(s.endedAt)}`}
                />
              ))}
            </Group>
          </Section>

          {conflicts.length > 1 ? (
            <p className="mt-copy mt-dim mt-mt-3">{conflicts.length - 1} more to resolve after this.</p>
          ) : null}
        </>
      ) : null}
    </Sheet>
  )
}
