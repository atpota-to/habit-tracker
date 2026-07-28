import { useState, useEffect } from 'react'
import GoalPicker from './GoalPicker.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import { goalLine } from './grain/spec.js'
import { setGoal, clearGoal } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'

// Single, unified goal editor for the tracker detail sheet's Settings. Reuses the
// shared create-flow pickers (GoalPicker → GoalParamsForm → GoalFieldBinding) so a
// goal can be added, changed, or REMOVED at any time — not just at create. The
// editor is fully controlled off a local `draft` (#goal object | null); "None" in
// the picker clears the draft, and Save persists via setGoal / clearGoal. A Project
// carries no Axis-2 goal — it renders the milestone editor instead.
//
// GRAIN: no accordion — the goal is one of the four things a tracker IS, so it is
// on the screen. The top row states the goal in one line of plain words (derived,
// so it reads in the accent) and the editor sits directly underneath it.

// The scale a goal's numbers are written in: a dataset goal bound to a column
// reads that column's decimals, everything else the tracker's own.
function scaleForGoal(v, goal) {
  if (goal?.basis === 'field' && goal.key) return (v.fields || []).find((f) => f.key === goal.key)?.scale || 0
  if (goal?.basis === 'count' || goal?.basis === 'rollup') return 0
  return v.scale || 0
}

export default function GoalSettings({ tracker }) {
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const inputMethod = inputMethodOf(tracker)
  const stored = goalOf(tracker)

  const [draft, setDraft] = useState(stored)
  // Reset only when the sheet shows a different tracker — resetting on every record
  // write (updatedAt / an unrelated setting) would clobber an in-progress goal edit.
  useEffect(() => {
    setDraft(goalOf(tracker))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  // A Project's milestones are edited in place at the top of the detail sheet
  // (ProjectDetail) — no separate Settings editor.
  if (substrate === 'project') return null

  const dirty = JSON.stringify(draft ?? null) !== JSON.stringify(stored ?? null)

  const save = () => {
    if (draft) setGoal(tracker, draft)
    else clearGoal(tracker)
    pushToast(draft ? 'Goal saved' : 'Goal removed', 'success')
  }

  const words = goalLine(draft, scaleForGoal(v, draft))

  return (
    <Section label="Goal">
      <div className="g-stack">
        <Group>
          <Row
            units={1}
            label={dirty ? 'Will read' : 'Reads'}
            value={words === 'none' ? 'No goal — just capture' : words}
            tone={words === 'none' ? 'quiet' : 'accent'}
          />
        </Group>
        <GoalPicker
          substrate={substrate}
          inputMethod={inputMethod}
          scale={v.scale || 0}
          unit={v.unit || ''}
          rating={v.rating || null}
          fields={v.fields || []}
          rollups={v.rollups || []}
          goal={draft}
          onChange={setDraft}
        />
        {dirty && (
          <Btn variant="primary" onClick={save}>
            {draft ? 'Save goal' : 'Remove goal'}
          </Btn>
        )}
      </div>
    </Section>
  )
}
