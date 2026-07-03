import { useState, useEffect } from 'react'
import { Plus, X, ChevronUp, ChevronDown, Link2, Unlink } from 'lucide-react'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import {
  useTrackers,
  addMilestone,
  addLinkedMilestone,
  relinkMilestone,
  removeMilestone,
  renameMilestone,
  moveMilestone,
} from '../state/trackerStore.js'

// Live milestone editor mounted inside a Project's Settings (from GoalSettings).
// Unlike the create-flow ProjectMilestoneBuilder (a controlled draft that emits a
// whole array), this persists each structural edit through the granular store
// mutations — so manual `done` state and the linked-milestone stripping invariant
// (never write `done`/`doneAt` on a `trackerUri` row) are preserved by the store's
// single write chokepoint. Rows are keyed by milestone id, so local title edits and
// reorders keep their component state.

function MilestoneRow({ tracker, m, index, total, onLink }) {
  const [title, setTitle] = useState(m.title || '')
  // Re-seed only when this row becomes a different milestone (never mid-edit).
  useEffect(() => setTitle(m.title || ''), [m.id])

  const commit = () => {
    const t = title.trim()
    if (t && t !== m.title) renameMilestone(tracker, m.id, t)
    else if (!t) setTitle(m.title || '')
  }

  return (
    <div className="ms-build-row">
      {m.trackerUri && <Link2 size={14} className="muted" aria-label="Linked milestone" />}
      <input
        className="input grow"
        value={title}
        onChange={(e) => setTitle(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => e.key === 'Enter' && e.currentTarget.blur()}
        placeholder="Milestone"
        maxLength={200}
        aria-label="Milestone title"
      />
      <div className="field-move-col">
        <button className="vocab-move" type="button" onClick={() => moveMilestone(tracker, m.id, -1)} disabled={index === 0} aria-label="Move up">
          <ChevronUp size={14} />
        </button>
        <button className="vocab-move" type="button" onClick={() => moveMilestone(tracker, m.id, 1)} disabled={index === total - 1} aria-label="Move down">
          <ChevronDown size={14} />
        </button>
      </div>
      {m.trackerUri ? (
        <button className="btn btn-icon btn-ghost" type="button" onClick={() => relinkMilestone(tracker, m.id, '')} aria-label="Unlink (make manual)">
          <Unlink size={15} />
        </button>
      ) : (
        <button className="btn btn-icon btn-ghost" type="button" onClick={onLink} aria-label="Link a tracker">
          <Link2 size={15} />
        </button>
      )}
      <button className="btn btn-icon btn-ghost" type="button" onClick={() => removeMilestone(tracker, m.id)} aria-label="Remove milestone">
        <X size={15} />
      </button>
    </div>
  )
}

export default function ProjectMilestoneSettings({ tracker }) {
  const store = useTrackers()
  const live = (store.trackers || []).find((t) => t.uri === tracker.uri) || tracker
  const milestones = live.value?.milestones || []

  const [text, setText] = useState('')
  const [addLinking, setAddLinking] = useState(false)
  const [relinkId, setRelinkId] = useState(null)

  const linkedUris = milestones.map((m) => m.trackerUri).filter(Boolean)
  const exclude = [tracker.uri, ...linkedUris]

  const addManual = () => {
    const t = text.trim()
    if (!t) return
    addMilestone(live, t)
    setText('')
  }
  const addLinked = (picked) => {
    addLinkedMilestone(live, { trackerUri: picked.uri, title: picked.value?.name || 'Linked goal' })
    setAddLinking(false)
  }
  const doRelink = (picked) => {
    if (relinkId) relinkMilestone(live, relinkId, picked.uri)
    setRelinkId(null)
  }

  return (
    <div className="stack" style={{ gap: 10, marginTop: 8 }}>
      {milestones.length > 0 && (
        <div className="stack" style={{ gap: 6 }}>
          {milestones.map((m, i) => (
            <div key={m.id}>
              <MilestoneRow
                tracker={live}
                m={m}
                index={i}
                total={milestones.length}
                onLink={() => setRelinkId((cur) => (cur === m.id ? null : m.id))}
              />
              {relinkId === m.id && (
                <div style={{ marginTop: 6 }}>
                  <LinkedTrackerPicker onPick={doRelink} excludeUris={exclude} />
                </div>
              )}
            </div>
          ))}
        </div>
      )}

      <div className="row" style={{ gap: 8 }}>
        <input
          className="input grow"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), addManual())}
          placeholder="Add a milestone"
          maxLength={200}
          aria-label="New milestone"
        />
        <button className="btn" type="button" onClick={addManual} disabled={!text.trim()} aria-label="Add milestone">
          <Plus size={16} />
        </button>
      </div>

      <button type="button" className="chip chip-ghost" onClick={() => setAddLinking((o) => !o)} aria-expanded={addLinking}>
        <Link2 size={13} /> {addLinking ? 'Cancel link' : 'Link a tracker as a milestone'}
      </button>
      {addLinking && <LinkedTrackerPicker onPick={addLinked} excludeUris={exclude} />}

      <p className="tiny muted" style={{ margin: 0 }}>
        Linked milestones auto-complete when the linked tracker’s goal is met. Manual ones you tick off yourself.
      </p>
    </div>
  )
}
