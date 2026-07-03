import { useState, useEffect } from 'react'
import { Check, X, Trash2, ChevronUp, ChevronDown } from 'lucide-react'
import ProgressRing from './ProgressRing.jsx'
import LinkedMilestoneRow from './LinkedMilestoneRow.jsx'
import {
  toggleMilestone,
  removeMilestone,
  renameMilestone,
  moveMilestone,
  projectPercent,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { projectPace } from '../utils/pace.js'

// One MANUAL milestone row in edit mode: reorder arrows, inline rename (commits
// on blur/Enter), remove. Rename state is local so typing doesn't write through
// until committed.
function MilestoneEditRow({ tracker, m, first, last }) {
  const [title, setTitle] = useState(m.title)
  useEffect(() => setTitle(m.title), [m.title])
  const commit = () => {
    const t = title.trim()
    if (t && t !== m.title) renameMilestone(tracker, m.id, t)
    else setTitle(m.title)
  }
  return (
    <div className="ms-item">
      <div className="col" style={{ gap: 0 }}>
        <button className="ms-move" onClick={() => moveMilestone(tracker, m.id, -1)} disabled={first} aria-label="Move up">
          <ChevronUp size={14} />
        </button>
        <button className="ms-move" onClick={() => moveMilestone(tracker, m.id, 1)} disabled={last} aria-label="Move down">
          <ChevronDown size={14} />
        </button>
      </div>
      <input
        className="input grow"
        value={title}
        onChange={(e) => setTitle(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => e.key === 'Enter' && e.currentTarget.blur()}
        maxLength={200}
        aria-label="Milestone title"
      />
      <button className="btn btn-icon btn-ghost danger-text" onClick={() => removeMilestone(tracker, m.id)} aria-label="Remove milestone">
        <Trash2 size={15} />
      </button>
    </div>
  )
}

export default function ProjectDetail({ tracker }) {
  const v = tracker.value || {}
  const ms = v.milestones || []
  // Linked-aware weighted completion. Indeterminate (linked-but-unloaded) rows
  // keep the ring from painting a false 100%.
  const { percent, indeterminate } = projectPercent(tracker)
  const doneCount = projectMilestoneStatus(tracker).filter((r) => r.done).length
  const pace = projectPace({ startDate: v.startDate, targetDate: v.targetDate, actualPct: percent })
  const [editing, setEditing] = useState(false)
  useEffect(() => setEditing(false), [tracker.uri])

  return (
    <div className="stack">
      <div className="row" style={{ gap: 14 }}>
        <ProgressRing value={indeterminate ? 0 : percent} size={64} stroke={6}>
          <span className="pct tnum">{indeterminate ? '—' : `${Math.round(percent * 100)}%`}</span>
        </ProgressRing>
        <div className="grow">
          <div className="strong">
            {doneCount} of {ms.length} done
          </div>
          {pace.hasPace && !indeterminate && (
            <span className={`pace-chip ${pace.onPace ? 'on' : 'off'}`} style={{ marginTop: 6 }}>
              {pace.onPace ? 'on track' : 'behind'}
            </span>
          )}
        </div>
        {ms.length > 0 && (
          <button className="linklike" onClick={() => setEditing((o) => !o)} aria-pressed={editing}>
            {editing ? 'Done editing' : 'Edit list'}
          </button>
        )}
      </div>
      <div className="ms-list">
        {ms.map((m, i) => {
          if (m.trackerUri) {
            return <LinkedMilestoneRow key={m.id} tracker={tracker} m={m} editing={editing} />
          }
          if (editing) {
            return <MilestoneEditRow key={m.id} tracker={tracker} m={m} first={i === 0} last={i === ms.length - 1} />
          }
          return (
            <div key={m.id} className={`ms-item${m.done ? ' done' : ''}`}>
              <button className={`ms-check${m.done ? ' done' : ''}`} onClick={() => toggleMilestone(tracker, m.id)} aria-label="Toggle milestone">
                <Check size={15} strokeWidth={3} />
              </button>
              <span className="ms-text">{m.title}</span>
              <button className="btn btn-icon btn-ghost" onClick={() => removeMilestone(tracker, m.id)} aria-label="Remove">
                <X size={15} />
              </button>
            </div>
          )
        })}
        {ms.length === 0 && <div className="muted small">No milestones yet. Add one below.</div>}
      </div>
    </div>
  )
}
