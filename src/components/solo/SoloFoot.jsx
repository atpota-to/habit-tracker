import { useEffect, useState } from 'react'
import Btn from '../mt/Btn.jsx'
import Jot from '../mt/Jot.jsx'
import NumberEntryBar from '../NumberEntryBar.jsx'
import ChoiceBar from '../ChoiceBar.jsx'
import ClockBar from '../ClockBar.jsx'
import { liveMatchRkey } from '../GameDetail.jsx'
import { substrateOf, inputMethodOf } from '../../constants/kinds.js'
import { hasConnection } from '../../utils/connection.js'
import { addListEntry, addMilestone, toggleMilestone, projectMilestoneStatus } from '../../state/trackerStore.js'
import { openLogComposer, openFormComposer, openScorecard } from '../../state/uiStore.js'
import { dayName } from '../../utils/timeline.js'
import { useStepsEdit, toggleStepsEdit } from './stepsEdit.js'

/**
 * The solo's foot — MULTITRACK §G. ONE place to write, at the thumb:
 *
 *   number  → the mechanic its input method calls for (NumberEntryBar)
 *   time    → the transport (ClockBar)
 *   list    → a Jot (note) · "Write" (composer) · the vocabulary (choice)
 *   dataset → "+ Row", "Repeat <day>" and "Fields"
 *   game    → "New match" / "Resume match"
 *   project → "Mark step n done", "Add a step" and "Edit list"
 *
 * A CONNECTED track has no mechanic: it says where its figures come from
 * instead, because the store refuses a manual write while a collection is
 * feeding it. An archived track says the same about unarchiving.
 */
export default function SoloFoot({ tracker, entries = [], onSettings }) {
  const substrate = substrateOf(tracker)
  const stepsEditing = useStepsEdit(tracker.uri)
  const method = inputMethodOf(tracker)
  const archived = !!tracker.value?.archivedAt
  const connected = hasConnection(tracker)

  const [step, setStep] = useState('')
  const [adding, setAdding] = useState(false)
  useEffect(() => {
    setStep('')
    setAdding(false)
  }, [tracker.uri])

  if (connected) {
    return (
      <div className="mt-solo-foot">
        <span className="mt-s mt-dim mt-ellipsis">auto · {tracker.value.connection.collection}</span>
      </div>
    )
  }

  if (archived) {
    return (
      <div className="mt-solo-foot">
        <span className="mt-s mt-dim mt-ellipsis">Archived. Unarchive it in Settings to log again.</span>
      </div>
    )
  }

  if (substrate === 'number') return <NumberEntryBar tracker={tracker} entries={entries} />
  if (substrate === 'time') return <ClockBar tracker={tracker} />

  if (substrate === 'list') {
    if (method === 'choice') return <ChoiceBar tracker={tracker} />
    if (method === 'composer') {
      return (
        <div className="mt-solo-foot">
          <div className="mt-solo-foot-row">
            <Btn variant="ink" size="l" onClick={() => openLogComposer(tracker.uri)}>
              Write an entry
            </Btn>
          </div>
        </div>
      )
    }
    return (
      <div className="mt-solo-foot">
        <Jot
          placeholder="What happened?"
          maxLength={3000}
          ariaLabel={`Write a line in ${tracker.value?.name || 'this list'}`}
          onCommit={(text) => addListEntry(tracker, { text })}
        />
      </div>
    )
  }

  if (substrate === 'dataset') {
    // Solo-Dataset.dc.html's foot is "+ Row · Repeat Fri 18 · Fields". Repeat
    // opens the same composer with the latest row's values already filled in
    // (`from`, never `rkey`): a new row, not an edit. Absent until there is a
    // row to repeat.
    const last = [...entries]
      .filter((e) => e?.rkey && e?.value?.date)
      .sort((a, b) => String(a.value.createdAt || '').localeCompare(String(b.value.createdAt || '')))
      .pop()
    return (
      <div className="mt-solo-foot">
        <div className="mt-solo-foot-row">
          <Btn variant="ink" size="l" onClick={() => openFormComposer(tracker.uri)}>
            + Row
          </Btn>
          {last ? (
            <Btn
              variant="line"
              size="l"
              onClick={() => openFormComposer(tracker.uri, null, { from: last.rkey })}
              ariaLabel={`Add a row filled in from ${dayName(last.value.date)}`}
            >
              Repeat {dayName(last.value.date)}
            </Btn>
          ) : null}
          <Btn variant="text" size="s" className="mt-right" onClick={onSettings}>
            Fields
          </Btn>
        </div>
      </div>
    )
  }

  if (substrate === 'game') {
    const live = liveMatchRkey(entries)
    return (
      <div className="mt-solo-foot">
        <div className="mt-solo-foot-row">
          <Btn variant="ink" size="l" onClick={() => openScorecard(tracker.uri, live)}>
            {live ? 'Resume the match' : 'New match'}
          </Btn>
        </div>
      </div>
    )
  }

  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker) || []
    const openIdx = rows.findIndex((m) => !m.done && !m.linked)
    const next = openIdx >= 0 ? rows[openIdx] : null
    const add = () => {
      const t = step.trim()
      if (!t) return
      addMilestone(tracker, t)
      setStep('')
    }
    return (
      <div className="mt-solo-foot">
        {/* Solo-Project.dc.html's foot is ONE 72px row of words — it is the
            dock's action row on a phone, so it never grows a second line:
            while a step is being named the field takes the row's place, and
            Enter (or "Add it") commits it, Escape (or "Cancel") lets go. */}
        {adding ? (
          <div className="mt-solo-foot-row">
            <input
              className="mt-input mt-grow"
              placeholder="Name a step"
              value={step}
              maxLength={200}
              aria-label="Name a step"
              autoFocus
              onChange={(e) => setStep(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  add()
                } else if (e.key === 'Escape') {
                  setAdding(false)
                  setStep('')
                }
              }}
            />
            <Btn variant="line" size="s" onClick={add} disabled={!step.trim()}>
              Add it
            </Btn>
            <Btn
              variant="text"
              size="s"
              onClick={() => {
                setAdding(false)
                setStep('')
              }}
            >
              Cancel
            </Btn>
          </div>
        ) : (
        <div className="mt-solo-foot-row">
          {next ? (
            <Btn
              variant="ink"
              size="l"
              onClick={() => toggleMilestone(tracker, next.id)}
              ariaLabel={`Mark step ${openIdx + 1} done — ${next.title || 'untitled'}`}
            >
              Mark step {openIdx + 1} done
            </Btn>
          ) : null}
          <Btn
            variant="line"
            size="l"
            aria-expanded={adding}
            onClick={() => {
              setAdding((a) => !a)
              setStep('')
            }}
          >
            Add a step
          </Btn>
          {/* Solo-Project.dc.html's escape word at the right edge: the same
              edit mode the Steps section's own word drives (solo/stepsEdit.js
              holds the flag, because body and foot are different subtrees). */}
          {rows.length ? (
            <Btn
              variant="text"
              size="s"
              className="mt-right"
              aria-pressed={stepsEditing}
              onClick={() => toggleStepsEdit(tracker.uri)}
            >
              {stepsEditing ? 'Done' : 'Edit list'}
            </Btn>
          ) : null}
        </div>
        )}
      </div>
    )
  }

  return null
}
