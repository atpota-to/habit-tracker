// First run, step 1 (D0a): "What would you like to keep track of?" The
// artboard's ideas as chips you can press (several), anything else typed
// under them, and "More ideas" grouped by interest from the preset catalogue
// (constants/onboardingPresets.js through utils/firstRunIdeas.js). On a
// replay, what the account already tracks shows pressed-off with "tracking"
// beside it and can't be picked again.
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
// page as it always was. A catalogue idea with a suggestion's name ("Songs
// played"), or counting what one counts ("Discover 100 new artists" beside
// New artists), is left out of More ideas while the suggestion is offered.
import { useId, useState } from 'react'
import { Button, ChipToggle, ChoiceCard, ChoiceGroup, Disclosure, Field, Icons, RowIcon } from '../../ui'
import { IDEAS, ideaGroups } from '../../utils/firstRunIdeas.js'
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
            note={tracking ? 'tracking' : i.note}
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

export default function IdeasStep({ titleId, titleRef, picked, onToggle, custom, typed, onTyped, onAdd, notice, have, suggestions = [], suggestionsAt = 'top' }) {
  const moreId = useId()
  const noticeId = useId()
  const apps = suggestions.length ? <AppSuggestions suggestions={suggestions} picked={picked} onToggle={onToggle} /> : null
  // "Songs played" is offered once: by the app that has the plays. So is
  // "Discover 100 new artists", which New artists counts under another name.
  const groups = suggestions.length
    ? GROUPS.map((g) => ({ ...g, ideas: g.ideas.filter((i) => !suggestions.some((x) => sameIdea(x, i))) })).filter((g) => g.ideas.length)
    : GROUPS
  return (
    <>
      <div className={s.head}>
        <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
          What would you like to keep track of?
        </h1>
        <p className={s.lede}>Pick a few to start. You can change any of it later.</p>
      </div>
      {suggestionsAt === 'top' && apps}
      <Chips ideas={[...IDEAS, ...custom]} picked={picked} onToggle={onToggle} have={have} labelledBy={titleId} />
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
      <Disclosure title="More ideas" meta="by interest" headingLevel={2} className={s.more}>
        <div className={s.groups}>
          {groups.map((g) => (
            <div key={g.id} className={s.group}>
              <h3 id={`${moreId}-${g.id}`} className={s.groupTitle}>
                {g.label}
              </h3>
              <Chips ideas={g.ideas} picked={picked} onToggle={onToggle} have={have} labelledBy={`${moreId}-${g.id}`} />
            </div>
          ))}
        </div>
      </Disclosure>
    </>
  )
}
