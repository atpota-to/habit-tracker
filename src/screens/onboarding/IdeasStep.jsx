// First run, step 1 (D0a): "What would you like to keep track of?" The
// ideas as chips you can press (several), anything else typed under them,
// and "More ideas": the catalogue's groups (constants/onboardingPresets.js
// through utils/firstRunIdeas.js) as a row of chips, one chosen at a time,
// whose ideas show under it (D-60). Each idea's chip says under its name
// what it will be ("8 a day", "24 a year", "a clock", "counts itself":
// utils/presetNotes.js), and a group's chip how many of its ideas are
// picked. On a replay, what the account already tracks shows pressed-off
// with "tracking" under it and can't be picked again.
//
// The groups' row scrolls sideways under 1000px, its edges fading while
// more is hidden (ui/scrollEdges.js), so the ideas it opens stay directly
// under the chip that opened them; from 1000px it wraps. No group is chosen
// to begin with, so the step opens as short as it was.
//
// The typed words live in FirstRun (`typed`), so Next adds what is still in
// the field and Back finds it again. Words that name an idea already on the
// page ("water") press that chip rather than adding a second Water; words
// for something the account already tracks say so (`notice`).
//
// "From your other apps" (D-45): when the account's other apps hold something
// recent (FirstRun reads them: hooks/useAppSuggestions.js), a tracker that
// counts each is offered as a row with its figure, three at first. None is
// ticked for you: a pick makes a tracker. It sits above the ideas, or under
// them when it arrived after picking had begun (`suggestionsAt`), so nothing
// moves under a finger. An account with nothing recent elsewhere sees the
// page as it always was. An idea with a suggestion's name ("Songs played",
// "Books"), or counting what one counts under another name
// (appSuggestions.js#sameIdea), is left out while the suggestion is offered.
import { useId, useState } from 'react'
import { Button, ChipRadio, ChipToggle, ChoiceCard, ChoiceGroup, Emoji, Field, Icons, RowIcon } from '../../ui'
import { useScrollEdges } from '../../ui/scrollEdges.js'
import { IDEAS, ideaGroups, pickedCount } from '../../utils/firstRunIdeas.js'
import { SUGGESTIONS_NOTE, SUGGESTIONS_TITLE, moreSuggestionsWords, sameIdea, shownSuggestions } from '../../utils/appSuggestions.js'
import TrackerGlyph from '../shared/TrackerGlyph.jsx'
import s from './FirstRun.module.css'

const GROUPS = ideaGroups()

function AppSuggestions({ suggestions, picked, onToggle }) {
  const headId = useId()
  const noteId = useId()
  const [all, setAll] = useState(false)
  const { shown, hidden } = shownSuggestions(suggestions, { all, picked })
  const value = shown.filter((i) => picked.includes(i.id)).map((i) => i.id)
  return (
    <section aria-labelledby={headId} className={s.apps}>
      <div className={s.appsHead}>
        <h2 id={headId} className={s.h2}>
          {SUGGESTIONS_TITLE}
        </h2>
        <p id={noteId} className={s.appsNote}>
          {SUGGESTIONS_NOTE}
        </p>
      </div>
      <ChoiceGroup
        legend={SUGGESTIONS_TITLE}
        hideLegend
        type="checkbox"
        value={value}
        aria-describedby={noteId}
        onChange={(next) => {
          for (const i of shown) {
            const on = next.includes(i.id)
            if (on !== value.includes(i.id)) onToggle(i, on)
          }
        }}
      >
        {shown.map((i) => (
          <ChoiceCard
            key={i.id}
            value={i.id}
            layout="wide"
            align="center"
            title={i.label}
            description={i.description}
            icon={<RowIcon color={i.preset.color} icon={<TrackerGlyph emoji={i.preset.icon} />} />}
          />
        ))}
      </ChoiceGroup>
      {hidden > 0 && (
        <Button variant="text" size="sm" className={s.appsMore} onClick={() => setAll(true)}>
          {moreSuggestionsWords(hidden)}
        </Button>
      )}
    </section>
  )
}

function Chips({ ideas, picked, onToggle, have, labelledBy, label }) {
  return (
    <div role="group" aria-labelledby={labelledBy} aria-label={labelledBy ? undefined : label} className={s.chips}>
      {ideas.map((i) => {
        const tracking = have(i)
        return (
          <ChipToggle
            key={i.id}
            pressed={picked.includes(i.id)}
            sub={tracking ? 'tracking' : i.note}
            disabled={tracking}
            onChange={(on) => onToggle(i, on)}
          >
            {i.label}
          </ChipToggle>
        )
      })}
    </div>
  )
}

/**
 * "More ideas": the groups as chips, one chosen at a time, and the chosen
 * one's ideas under them. A group's chip counts its picks ("Fitness 2"), so
 * what was picked in a group no longer open is still in view.
 */
function MoreIdeas({ groups, picked, onToggle, have }) {
  const headId = useId()
  const name = useId()
  const [open, setOpen] = useState(null)
  const row = useScrollEdges('x')
  const group = groups.find((g) => g.id === open) || null
  return (
    <section aria-labelledby={headId} className={s.more}>
      <h2 id={headId} className={s.h2}>
        More ideas
      </h2>
      <fieldset className={s.groupSet}>
        <legend className="sr">Kind of idea</legend>
        <div ref={row} className={s.groupRow}>
          {groups.map((g) => {
            const n = pickedCount(g, picked)
            return (
              <ChipRadio
                key={g.id}
                name={name}
                value={g.id}
                checked={g.id === open}
                onChange={() => setOpen(g.id)}
                className={s.groupChip}
                label={
                  <>
                    <Emoji size={16}>{g.emoji}</Emoji>
                    {g.label}
                    {n > 0 && (
                      <span className={s.groupCount}>
                        <span aria-hidden="true">{n}</span>
                        <span className="sr">{n} picked</span>
                      </span>
                    )}
                  </>
                }
              />
            )
          })}
        </div>
      </fieldset>
      {group && <Chips ideas={group.ideas} picked={picked} onToggle={onToggle} have={have} label={`${group.label} ideas`} />}
    </section>
  )
}

export default function IdeasStep({ titleId, titleRef, picked, onToggle, custom, typed, onTyped, onAdd, notice, have, suggestions = [], suggestionsAt = 'top' }) {
  const noticeId = useId()
  const apps = suggestions.length ? <AppSuggestions suggestions={suggestions} picked={picked} onToggle={onToggle} /> : null
  // "Songs played" is offered once: by the app that has the plays. So is an
  // idea that counts what a suggestion counts, whatever it is called.
  const offered = (i) => !suggestions.some((x) => sameIdea(x, i))
  const top = suggestions.length ? IDEAS.filter(offered) : IDEAS
  const groups = suggestions.length ? GROUPS.map((g) => ({ ...g, ideas: g.ideas.filter(offered) })).filter((g) => g.ideas.length) : GROUPS
  return (
    <>
      <div className={s.head}>
        <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
          What would you like to keep track of?
        </h1>
        <p className={s.lede}>Pick a few to start. You can change any of it later.</p>
      </div>
      {suggestionsAt === 'top' && apps}
      <Chips ideas={[...top, ...custom]} picked={picked} onToggle={onToggle} have={have} labelledBy={titleId} />
      <form
        className={s.other}
        onSubmit={(e) => {
          e.preventDefault()
          onAdd(typed)
        }}
      >
        <Field
          label="Something else to track"
          hideLabel
          placeholder="Something else? Type it"
          leading={<Icons.plus size={18} />}
          value={typed}
          maxLength={64}
          onChange={(e) => onTyped(e.target.value)}
          enterKeyHint="done"
          autoComplete="off"
          aria-describedby={notice ? noticeId : undefined}
          trailing={
            typed.trim() ? (
              <Button type="submit" variant="secondary" size="sm" className={s.addBtn}>
                Add
              </Button>
            ) : null
          }
        />
        <p id={noticeId} className={s.otherNote} role="status">
          {notice}
        </p>
      </form>
      {suggestionsAt !== 'top' && apps}
      <MoreIdeas groups={groups} picked={picked} onToggle={onToggle} have={have} />
    </>
  )
}
