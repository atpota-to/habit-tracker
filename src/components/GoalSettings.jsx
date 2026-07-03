import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight } from 'lucide-react'
import GoalPicker from './GoalPicker.jsx'
import ProjectMilestoneSettings from './ProjectMilestoneSettings.jsx'
import { setGoal, clearGoal } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'

// Single, unified goal editor for the tracker detail sheet's Settings. Reuses the
// shared create-flow pickers (GoalPicker → GoalParamsForm → GoalFieldBinding) so a
// goal can be added, changed, or REMOVED at any time — not just at create. The
// editor is fully controlled off a local `draft` (#goal object | null); "None" in
// the picker clears the draft, and Save persists via setGoal / clearGoal. A Project
// carries no Axis-2 goal — it renders the milestone editor instead.

function GoalEditor({ tracker }) {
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

  const dirty = JSON.stringify(draft ?? null) !== JSON.stringify(stored ?? null)

  const save = () => {
    if (draft) setGoal(tracker, draft)
    else clearGoal(tracker)
    pushToast(draft ? 'Goal saved' : 'Goal removed', 'success')
  }

  return (
    <div className="stack" style={{ gap: 12, marginTop: 8 }}>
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
        <button className="btn btn-primary" onClick={save} style={{ marginTop: 4 }}>
          {draft ? 'Save goal' : 'Remove goal'}
        </button>
      )}
    </div>
  )
}

export default function GoalSettings({ tracker }) {
  const [open, setOpen] = useState(false)
  useEffect(() => setOpen(false), [tracker.uri])
  const isProject = substrateOf(tracker) === 'project'

  return (
    <div className="field">
      <button
        type="button"
        className="adv-toggle"
        onClick={() => setOpen((o) => !o)}
        aria-expanded={open}
      >
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>
          {isProject ? 'Milestones' : 'Goal'}
        </span>
      </button>
      {open && (isProject ? <ProjectMilestoneSettings tracker={tracker} /> : <GoalEditor tracker={tracker} />)}
    </div>
  )
}
