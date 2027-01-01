// First run, the last step (D0b): "When should we check in?" Evenings and
// Mornings, each a `times` check-in at this device's time (decision D-1: the
// clock time never goes on a record), with the line saying who joins which;
// then "Who can see each one", every pick with Public or Off your profile (a
// health one starts on neither, and Finish waits for it: D-35) and
// D0b's one honest sentence about what each means. Where spaces work on this
// account a pick's menu has a third choice, A private space (`choicesOf`:
// never for Books or Films), and the words under the first sentence say what
// it means, ending in the not-encrypted sentence, which follows every offer
// of a space; what it does to the check-in is said by the line under the
// times once one is picked (utils/firstRun.js#joinSentence, D-50). The landing's "How your
// data works" isn't folded in here: it would say the same two facts again
// (one fact, one place), and its "New trackers start here" can disagree with
// the pickers on a replay whose default isn't Public. Under the times, the
// check-in records' own sentence (D-2: they are public; the times set here
// aren't). No reminder words: a check-in reminds only once it is turned on in its settings, so
// nothing here promises one. When the picks make areas (D-27), first run's one
// line about them (`areaLine`, utils/areas.js#firstRunAreasLine) goes directly
// under the times, before that sentence; nothing else here names an area.
// When a pick was suggested from another app (D-45), one line under the list
// says how far back it starts (`pastLine`, utils/appSuggestions.js#pastLine):
// those past days become entries seen as the tracker is, so it is said where
// that is chosen.
//
// Each pick says under its name what it is about to be (D-58): its kind and
// its goal as the tracker will hold it, "A count · 8 times a day", "A
// workout · 500 km in all by 31 Dec" (a goal for the year is the share of it
// the rest of the year asks for: utils/yearGoal.js), and for Books and Films
// where they are kept, since who can see those is not this menu's to say
// (utils/trackerForm.js#ideaLine).
import { useMemo } from 'react'
import { Checkbox, CheckboxList, Emoji, Field, PrivacyNote, RowIcon, Select } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { CHECKIN_TIMES, SPACE_MEANS, ideaEmoji } from '../../utils/firstRun.js'
import { VISIBILITY, VISIBILITY_MEANS, ideaLine } from '../../utils/trackerForm.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import s from './FirstRun.module.css'

// A menu's options from its values ('public', 'unlisted', 'space'), in the three words (spec 7).
const optionsFor = (values) => values.map((value) => ({ value, label: VISIBILITY[value].title }))
const TWO = ['public', 'unlisted']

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

export default function SetupStep({ titleId, titleRef, ideas, times, onTimes, sentence, privacyLine, areaLine, pastLine, visibilityOf, onVisibility, choicesOf = () => TWO, missing = [], missingId }) {
  // A private space is offered on one row or more: its words go over the list.
  const spaces = ideas.some((i) => choicesOf(i).includes('space'))
  // What each pick will be, dated today and in the reader's units.
  const now = useMinute()
  const reader = useReader()
  const lines = useMemo(() => new Map(ideas.map((i) => [i.id, i.preset ? ideaLine(i.preset, { now }) : ''])), [ideas, now, reader])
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
        {areaLine && <p className={s.note}>{areaLine}</p>}
        {(times.evening.on || times.morning.on) && privacyLine && <p className={s.note}>{privacyLine}</p>}
      </div>

      {ideas.length > 0 && (
        <section aria-labelledby={`${titleId}-who`} className={s.who}>
          <h2 id={`${titleId}-who`} className={s.h2}>
            Who can see each one
          </h2>
          <p className={s.whoText}>
            {VISIBILITY_MEANS}
          </p>
          {spaces && (
            <PrivacyNote kind="space" tone="ink" notEncrypted={SPACE_COPY.notEncrypted} className={s.whoSpace}>
              {SPACE_MEANS}
            </PrivacyNote>
          )}
          <ul className={s.whoList}>
            {ideas.map((i) => (
              <li key={i.id} className={s.whoRow}>
                <RowIcon size={32} color={i.preset?.color || 'grey'} icon={<Emoji size={18}>{ideaEmoji(i)}</Emoji>} />
                <span className={s.whoName}>
                  <span className={s.whoLabel}>{i.label}</span>
                  {lines.get(i.id) && <span className={s.whoLine}>{lines.get(i.id)}</span>}
                </span>
                <Select
                  look="sunken"
                  label={`${i.label}: who can see it`}
                  value={visibilityOf(i)}
                  onChange={(v) => onVisibility(i, v)}
                  options={optionsFor(choicesOf(i))}
                  placeholder="Choose"
                  data-unpicked={missing.includes(i) ? '' : undefined}
                  aria-describedby={missing.includes(i) ? missingId : undefined}
                />
              </li>
            ))}
          </ul>
          {pastLine && <p className={s.note}>{pastLine}</p>}
        </section>
      )}
    </>
  )
}
