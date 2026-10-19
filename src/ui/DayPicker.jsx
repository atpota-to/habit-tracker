import { useId } from 'react'
import ChipRadioGroup from './ChipRadio.jsx'
import Field from './Field.jsx'
import s from './DayPicker.module.css'

/**
 * DayPicker: which day an entry is for, outside a check-in (spec 6 "Log
 * something": today, yesterday or a picked day; D4b). Three chip radios, and
 * when "Pick a day" is chosen a native date field under them (the platform's
 * calendar on a phone and on desktop, typing on a keyboard).
 *
 *   <DayPicker day={day} onDay={setDay} date={date} onDate={setDate} max={todayIso} />
 *
 * Props
 *   day, onDay(day)     'today' | 'yesterday' | 'pick'
 *   date, onDate(iso)   the picked day as "2026-10-14" (only used for 'pick')
 *   min, max            ISO dates for the field (max: today, so no future)
 *   legend              ("Day"; hidden, the sheet's title says what it is for)
 *   labels              { today, yesterday, pick, field } words
 *                       (defaults: Today, Yesterday, Pick a day, Which day)
 *   dateHint            a line under the field
 *
 * The caller turns the choice into a date and writes the entry; this only
 * chooses.
 */
export default function DayPicker({ day = 'today', onDay, date = '', onDate, min, max, legend = 'Day', labels = {}, dateHint, className }) {
  const id = useId()
  const words = { today: 'Today', yesterday: 'Yesterday', pick: 'Pick a day', field: 'Which day', ...labels }
  return (
    <div className={[s.root, className].filter(Boolean).join(' ')}>
      <ChipRadioGroup
        legend={legend}
        hideLegend
        name={`${id}-day`}
        value={day}
        onChange={onDay}
        options={[
          { value: 'today', label: words.today },
          { value: 'yesterday', label: words.yesterday },
          { value: 'pick', label: words.pick },
        ]}
      />
      {day === 'pick' && (
        <Field
          className={s.date}
          type="date"
          label={words.field}
          value={date}
          min={min}
          max={max}
          hint={dateHint}
          onChange={(e) => onDate?.(e.target.value)}
        />
      )}
    </div>
  )
}
