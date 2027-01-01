// The Reminders section of a check-in's setup (/check-ins/:id; plan P6.3,
// docs/design/reminders.md; spec 10.10, not drawn).
//
// One per-device switch, "Remind me on this device" (a native checkbox with
// the switch role), its state under it (not in this browser, add to the home
// screen first, blocked, the server isn't set up, waiting for Save, ...) and,
// while it can be used, the one sentence that says what turning it on sends
// where (decision D-1's note), both as the switch's description. The state and the words are
// utils/reminders.js#reminderRow; the flow is hooks/useReminders.js.
//
// An unavailable switch says aria-disabled rather than disabled, so it stays
// in the Tab order and its reason can be found; a press does nothing then.
// What a press led to (on, off, blocked, waiting for Save) is said once in a
// polite status, since the line under the switch changes without focus moving.
import { useEffect, useId, useRef, useState } from 'react'
import { Checkbox, Section } from '../../ui'
import { REMINDER_COPY, REMINDER_LABEL, reminderPrivacy } from '../../utils/reminders.js'
import s from './Checkins.module.css'
import r from './Reminders.module.css'

const SAID = {
  on: 'Reminders are on for this device.',
  off: 'Reminders are off for this device.',
  permission: 'Reminders are off for this device.',
  pending: REMINDER_COPY.pending,
  blocked: REMINDER_COPY.blocked,
}

export default function RemindersSection({ reminder }) {
  const { row, toggle, kind } = reminder
  const id = useId()
  // The state's line and, while the switch can be used, the privacy sentence:
  // both under the label, so the switch is described by them (Checkbox's
  // description) and they read as one block with it.
  const lines = [row.description, row.showPrivacy ? reminderPrivacy(kind) : ''].filter(Boolean)
  const description = lines.length ? (
    <>
      {lines.map((l, i) => (
        <span key={i} className={i ? `${r.line} ${r.privacy}` : r.line}>
          {l}
        </span>
      ))}
    </>
  ) : undefined
  const [said, setSaid] = useState('')
  const last = useRef(row.state)
  useEffect(() => {
    const was = last.current
    last.current = row.state
    if (was === row.state || !(was === 'turning-on' || was === 'turning-off')) return
    setSaid(SAID[row.state] || row.description || '')
  }, [row.state, row.description])

  const busy = row.state === 'turning-on' || row.state === 'turning-off'
  const look = [s.inset, r.switch, row.disabled && r.unavailable, busy && r.busy].filter(Boolean).join(' ')

  return (
    <Section title="Reminders" className={s.panel}>
      <div className={s.tight}>
        <Checkbox
          id={id}
          className={look}
          role="switch"
          label={REMINDER_LABEL}
          description={description}
          checked={row.checked}
          aria-disabled={row.disabled || undefined}
          aria-busy={busy || undefined}
          data-state={row.state}
          onChange={(e) => toggle(e.target.checked)}
        />
      </div>
      <p className="sr" role="status" aria-live="polite">
        {said}
      </p>
    </Section>
  )
}
