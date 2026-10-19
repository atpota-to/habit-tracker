// First run, the last step (D0b): "When should we check in?" Evenings and
// Mornings, each a `times` check-in at this device's time (decision D-1: the
// clock time never goes on a record), with the line saying who joins which;
// then "Who can see each one", every pick with Public or Off your profile and
// the one honest sentence about what each means.
import { Checkbox, CheckboxList, Field, Select } from '../../ui'
import { CHECKIN_TIMES } from '../../utils/firstRun.js'
import s from './FirstRun.module.css'

const VISIBILITY = [
  { value: 'public', label: 'Public' },
  { value: 'unlisted', label: 'Off your profile' },
]

function TimeRow({ k, times, onTimes }) {
  const def = CHECKIN_TIMES[k]
  const cur = times[k]
  return (
    <Checkbox
      row
      label={def.label}
      checked={cur.on}
      onChange={(e) => onTimes({ ...times, [k]: { ...cur, on: e.target.checked } })}
      trailing={
        <Field
          type="time"
          label={`${def.name} check-in time`}
          hideLabel
          value={cur.time}
          className={s.time}
          onChange={(e) => {
            const v = e.target.value
            if (/^\d{2}:\d{2}$/.test(v)) onTimes({ ...times, [k]: { ...cur, time: v } })
          }}
        />
      }
    />
  )
}

export default function SetupStep({ titleId, titleRef, ideas, times, onTimes, sentence, visibilityOf, onVisibility }) {
  return (
    <>
      <div className={s.head}>
        <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
          When should we check in?
        </h1>
      </div>
      <div className={s.times}>
        <CheckboxList legend="Check-in times" hideLegend hint={sentence || undefined}>
          <TimeRow k="evening" times={times} onTimes={onTimes} />
          <TimeRow k="morning" times={times} onTimes={onTimes} />
        </CheckboxList>
        {(times.evening.on || times.morning.on) && (
          <p className={s.note}>There are no reminders yet. A check-in waits on Home from its time.</p>
        )}
      </div>

      {ideas.length > 0 && (
        <section aria-labelledby={`${titleId}-who`} className={s.who}>
          <h2 id={`${titleId}-who`} className={s.h2}>
            Who can see each one
          </h2>
          <p className={s.whoText}>
            Public puts it on your profile, like a Bluesky post. Off your profile keeps it out of the feed here, but it’s still public data, like an unlisted link.
          </p>
          <ul className={s.whoList}>
            {ideas.map((i) => (
              <li key={i.id} className={s.whoRow}>
                <span className={s.swatch} data-label={i.preset?.color || 'grey'} aria-hidden="true" />
                <span className={s.whoName}>
                  <span className={s.whoLabel}>{i.label}</span>
                  {i.sensitive && <span className={s.whoSub}>Suggested for {i.sensitive}</span>}
                </span>
                <Select
                  look="sunken"
                  label={`${i.label}: who can see it`}
                  value={visibilityOf(i)}
                  onChange={(v) => onVisibility(i, v)}
                  options={VISIBILITY}
                />
              </li>
            ))}
          </ul>
        </section>
      )}
    </>
  )
}
