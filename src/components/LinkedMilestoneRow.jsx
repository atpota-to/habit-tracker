import { Check, Link2, Unlink, Trash2, AlertTriangle } from 'lucide-react'
import { useTrackers, relinkMilestone, removeMilestone } from '../state/trackerStore.js'
import { deriveGoalStatus } from '../utils/goals.js'

// A LINKED project milestone: its completion is DERIVED from the linked tracker's
// goal (never stored). Read-only in normal mode; in edit mode it offers unlink
// (convert to a manual milestone) and remove. A missing / goalless / archived
// linked target renders a broken-link state — never a silent completion (R12).
export default function LinkedMilestoneRow({ tracker, m, editing }) {
  const { trackers, entriesByTracker } = useTrackers()
  const linked = trackers.find((t) => t.uri === m.trackerUri)
  // entries === null (not undefined) marks "linked tracker present but entries
  // not loaded" → indeterminate; missing tracker → broken.
  const entries = linked ? entriesByTracker[m.trackerUri] ?? null : null
  const status = deriveGoalStatus(linked, entries)
  const indeterminate = !linked ? false : !!status.indeterminate
  const done = status.met === true
  const broken = !linked || (!indeterminate && status.met == null)

  const sub = broken
    ? linked
      ? 'Linked tracker has no goal — unlink or set a goal'
      : 'Linked tracker missing — unlink to keep as a task'
    : indeterminate
      ? 'Loading…'
      : `${linked?.value?.name || 'Linked'}${status.label ? ` · ${status.label}` : ''}`

  return (
    <div className={`ms-item linked${done ? ' done' : ''}${broken ? ' broken' : ''}`}>
      <span className={`ms-check derived${done ? ' done' : ''}`} aria-label={done ? 'Complete' : 'Incomplete'}>
        {broken ? <AlertTriangle size={13} /> : done ? <Check size={15} strokeWidth={3} /> : <Link2 size={13} />}
      </span>
      <div className="grow">
        <span className="ms-text">{m.title}</span>
        <div className="tiny muted">{sub}</div>
      </div>
      {editing ? (
        <div className="row" style={{ gap: 4 }}>
          <button className="btn btn-icon btn-ghost" onClick={() => relinkMilestone(tracker, m.id, null)} aria-label="Unlink (convert to task)" title="Unlink">
            <Unlink size={15} />
          </button>
          <button className="btn btn-icon btn-ghost danger-text" onClick={() => removeMilestone(tracker, m.id)} aria-label="Remove milestone">
            <Trash2 size={15} />
          </button>
        </div>
      ) : (
        <span className="tiny muted" title="Auto-completes from the linked tracker">
          <Link2 size={13} />
        </span>
      )}
    </div>
  )
}
