import { useEffect } from 'react'
import { Check } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import { useTimerConflicts, resolveTimerConflict, trackerByUri } from '../state/trackerStore.js'
import { substrateStyle } from '../constants/kinds.js'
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
        <div className="stack gap-16 reconcile" style={substrateStyle('time')}>
          <div className="reconcile-head">
            <div className="reconcile-glyph">
              <TrackerGlyph icon={tracker?.value?.icon} substrate="time" size={18} />
            </div>
            <div>
              <div className="reconcile-name">{tracker?.value?.name || 'A time tracker'}</div>
              <div className="reconcile-sub tiny muted">
                This session was stopped on two devices. Pick the stop time to keep — the other is deleted.
              </div>
            </div>
          </div>

          <div className="reconcile-when tiny muted tnum">
            {dayLabel(conflict.startedAt.slice(0, 10))} · started {timeLabel(conflict.startedAt)}
          </div>

          <div className="reconcile-options">
            {conflict.sessions.map((s) => (
              <button key={s.rkey} type="button" className="reconcile-option" onClick={() => keep(s.rkey)}>
                <span className="reconcile-option-main">
                  <span className="reconcile-option-dur tnum">{formatDuration(s.seconds)}</span>
                  <span className="reconcile-option-end tiny muted tnum">stopped {timeLabel(s.endedAt)}</span>
                </span>
                <span className="reconcile-option-keep">
                  <Check size={15} strokeWidth={2.6} /> Keep
                </span>
              </button>
            ))}
          </div>

          {conflicts.length > 1 && (
            <div className="tiny muted">{conflicts.length - 1} more to resolve after this.</div>
          )}
        </div>
      )}
    </Sheet>
  )
}
