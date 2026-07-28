import { useEffect } from 'react'
import Sheet from './Sheet.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Glyph from './grain/Glyph.jsx'
import { useTimerConflicts, resolveTimerConflict, trackerByUri } from '../state/trackerStore.js'
import { formatDuration } from '../utils/duration.js'
import { dayLabel, timeLabel } from '../utils/format.js'

// Multi-device double-stop resolver. When the same running clock was stopped on
// two devices, each wrote a session sharing the singleton's exact startedAt (but
// its own stop time). This sheet shows one conflict at a time and lets the user
// pick the official stop time; the others are deleted. Resolving the last one
// closes the sheet. Reads live conflicts from the store, so it stays in sync as
// they're resolved (and if a background resync surfaces more).

export default function ReconcileTimerSheet({ open, onClose }) {
  const conflicts = useTimerConflicts()
  const conflict = conflicts[0] || null
  const tracker = conflict ? trackerByUri(conflict.trackerUri) : null

  // Nothing left to resolve → close (also covers resolving the final conflict).
  useEffect(() => {
    if (open && conflicts.length === 0) onClose()
  }, [open, conflicts.length, onClose])

  const keep = async (keepRkey) => {
    const drop = conflict.sessions.filter((s) => s.rkey !== keepRkey).map((s) => s.rkey)
    await resolveTimerConflict(conflict.trackerUri, drop)
    // The effect above closes the sheet once the last conflict clears.
  }

  return (
    <Sheet open={open} onClose={onClose} title="Which stop time?">
      {conflict && (
        <>
          <Group>
            <Row
              units={2}
              label={tracker?.value?.name || 'A time tracker'}
              sub={`${dayLabel(conflict.startedAt.slice(0, 10))} · started ${timeLabel(conflict.startedAt)}`}
              icon={tracker?.value?.icon ? <Glyph icon={tracker.value.icon} /> : undefined}
            />
          </Group>

          <p className="g-lede g-mt-3">
            This session was stopped on two devices. Pick the stop time to keep — the other is deleted.
          </p>

          <Section label="Keep this one">
            <Group>
              {conflict.sessions.map((s) => (
                <Row
                  key={s.rkey}
                  label={formatDuration(s.seconds)}
                  sub={`stopped ${timeLabel(s.endedAt)}`}
                  value="Keep"
                  chevron
                  onPress={() => keep(s.rkey)}
                />
              ))}
            </Group>
          </Section>

          {conflicts.length > 1 && (
            <p className="g-lede g-mt-3">{conflicts.length - 1} more to resolve after this.</p>
          )}
        </>
      )}
    </Sheet>
  )
}
