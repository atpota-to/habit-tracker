// First run, step 1 (D0a): "What would you like to keep track of?" The
// artboard's ideas as chips you can press (several), anything else typed
// under them, and "More ideas" grouped by interest from the preset catalogue
// (constants/onboardingPresets.js through utils/firstRunIdeas.js). On a
// replay, what the account already tracks shows pressed-off with "tracking"
// beside it and can't be picked again.
import { useId, useState } from 'react'
import { Button, ChipToggle, Disclosure, Field, Icons } from '../../ui'
import { IDEAS, customIdea, ideaGroups } from '../../utils/firstRunIdeas.js'
import s from './FirstRun.module.css'

const GROUPS = ideaGroups()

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

export default function IdeasStep({ titleId, titleRef, picked, onToggle, custom, onAddCustom, have }) {
  const [text, setText] = useState('')
  const moreId = useId()
  const add = () => {
    const idea = customIdea(text)
    if (!idea) return
    onAddCustom(idea)
    setText('')
  }
  return (
    <>
      <div className={s.head}>
        <h1 id={titleId} ref={titleRef} tabIndex={-1} className={s.title}>
          What would you like to keep track of?
        </h1>
        <p className={s.lede}>Pick a few to start. You can change any of it later.</p>
      </div>
      <Chips ideas={[...IDEAS, ...custom]} picked={picked} onToggle={onToggle} have={have} labelledBy={titleId} />
      <form
        className={s.other}
        onSubmit={(e) => {
          e.preventDefault()
          add()
        }}
      >
        <Field
          label="Something else to track"
          hideLabel
          placeholder="Something else? Type it"
          leading={<Icons.plus size={18} />}
          value={text}
          maxLength={64}
          onChange={(e) => setText(e.target.value)}
          enterKeyHint="done"
          autoComplete="off"
          trailing={
            text.trim() ? (
              <Button type="submit" variant="secondary" size="sm" className={s.addBtn}>
                Add
              </Button>
            ) : null
          }
        />
      </form>
      <Disclosure title="More ideas" meta="by interest" headingLevel={2} className={s.more}>
        <div className={s.groups}>
          {GROUPS.map((g) => (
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
