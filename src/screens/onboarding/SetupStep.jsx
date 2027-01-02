// First run, the last step (D0b): "When should we check in?" Evenings and
// Mornings, each a `times` check-in at this device's time (decision D-1: the
// clock time never goes on a record), with the line saying who joins which;
// then "Who can see each one", every pick with Public or Off your profile (a
// health one starts on neither, and Finish waits for it: D-35) and
// D0b's one honest sentence about what each means. Where spaces work on this
// account a pick's menu has a third choice, A private space (`choicesOf`:
// never for Books, Films or Coffee, and one line under the list says why:
// `lockLine`, utils/firstRun.js#libraryLockLine), and the words under the
// first sentence say what it means, ending in the not-encrypted sentence,
// which follows every offer of a space. Before the picks, so it is in view
// with the sentence about check-ins however many picks there are, each
// check-in the step makes has the same menu where a private one can be kept
// (D-50: `checkins`, utils/firstRun.js#checkinRows): Public or A private
// space; once a private pick joins it there is nothing to choose, so the row
// shows A private space with a lock in place of the menu, and the line under
// the times says why (utils/firstRun.js#joinSentence). The landing's
// "How your data works" isn't folded in here: it would say the same two facts
// again (one fact, one place), and its "New trackers start here" can disagree
// with the pickers on a replay whose default isn't Public. Under the times,
// the check-in records' own sentence (D-2: a public one's are public; the
// times set here aren't), only about check-ins the step really makes or adds
// to (`privacyLine`, utils/firstRun.js#checkinsLine: nothing when the picks
// leave no check-in anything to ask, or every one is private). No reminder
// words: a check-in reminds only once it is turned on in its settings, so
// nothing here promises one. When the picks make areas (D-27), first run's one
// line about them (`areaLine`, utils/areas.js#firstRunAreasLine) goes directly
// under the times, before that sentence; nothing else here names an area.
// When a pick was suggested from another app (D-45), one line under the list
// says how far back it starts (`pastLine`, utils/appSuggestions.js#pastLine):
// those past days become entries seen as the tracker is, so it is said where
// that is chosen.
//
// Each pick says under its name what it is about to be (D-60): its kind and
// its goal as the tracker will hold it, "A count · 8 times a day", "A
// workout · 500 km in all by 31 Dec" (a goal for the year is the share of it
// the rest of the year asks for: utils/yearGoal.js), and for Books,
// Films and Coffee where they are kept, since who can see those is not this menu's to say
// (utils/trackerForm.js#ideaLine).
import { useMemo } from 'react'
import { Checkbox, CheckboxList, Emoji, Field, Icons, PrivacyNote, RowIcon, Select } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { CHECKIN_TIMES, ideaMark, spaceMeans } from '../../utils/firstRun.js'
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

export default function SetupStep({
  titleId,
  titleRef,
  ideas,
  times,
  onTimes,
  sentence,
  privacyLine,
  areaLine,
  pastLine,
  lockLine,
  visibilityOf,
  onVisibility,
  choicesOf = () => TWO,
  checkins = [],
  onCheckin,
  missing = [],
  missingCheckins = [],
  missingId,
}) {
  // A private space is offered on one row or more: its words go over the list.
  const means = spaceMeans({ trackers: ideas.some((i) => choicesOf(i).includes('space')), checkins: checkins.some((c) => c.choices.includes('space')) })
  // What each pick will be, dated today and in the reader's units.
  const now = useMinute()
  const reader = useReader()
  const marks = useMemo(() => new Map(ideas.map((i) => [i.id, ideaMark(i)])), [ideas])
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
        {privacyLine && <p className={s.note}>{privacyLine}</p>}
      </div>

      {ideas.length > 0 && (
        <section aria-labelledby={`${titleId}-who`} className={s.who}>
          <h2 id={`${titleId}-who`} className={s.h2}>
            Who can see each one
          </h2>
          <p className={s.whoText}>
            {VISIBILITY_MEANS}
          </p>
          {means && (
            <PrivacyNote kind="space" tone="ink" notEncrypted={SPACE_COPY.notEncrypted} className={s.whoSpace}>
              {means}
            </PrivacyNote>
          )}
          <ul className={s.whoList}>
            {checkins.map((c) => {
              const unsaid = missingCheckins.some((m) => m.id === c.id)
              return (
                <li key={`checkin:${c.id}`} className={s.whoRow}>
                  <RowIcon size={32} tone="neutral" icon={<Icons.calendar size={18} />} />
                  <span className={s.whoName}>
                    <span className={s.whoLabel}>{c.label}</span>
                  </span>
                  {c.locked ? (
                    // A private pick decides it, so there is nothing to choose: its value, not a menu.
                    <span className={s.whoFixed}>
                      <Icons.lock size={14} />
                      {VISIBILITY[c.who]?.title}
                    </span>
                  ) : (
                    <Select
                      look="sunken"
                      label={`${c.label}: who can see it`}
                      value={c.who}
                      onChange={(v) => onCheckin?.(c.id, v)}
                      options={optionsFor(c.choices)}
                      placeholder="Choose"
                      data-unpicked={unsaid ? '' : undefined}
                      aria-describedby={unsaid ? missingId : undefined}
                    />
                  )}
                </li>
              )
            })}
            {ideas.map((i) => (
              <li key={i.id} className={s.whoRow}>
                <RowIcon size={32} color={marks.get(i.id).color} icon={<Emoji size={18}>{marks.get(i.id).icon}</Emoji>} />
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
          {lockLine && <p className={s.note}>{lockLine}</p>}
          {pastLine && <p className={s.note}>{pastLine}</p>}
        </section>
      )}
    </>
  )
}
