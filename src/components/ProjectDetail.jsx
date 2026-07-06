import { useState, useEffect, useRef, forwardRef } from 'react'
import { createPortal } from 'react-dom'
import {
  DndContext,
  DragOverlay,
  PointerSensor,
  TouchSensor,
  KeyboardSensor,
  useSensor,
  useSensors,
  closestCenter,
} from '@dnd-kit/core'
import {
  SortableContext,
  useSortable,
  arrayMove,
  verticalListSortingStrategy,
  sortableKeyboardCoordinates,
} from '@dnd-kit/sortable'
import { CSS } from '@dnd-kit/utilities'
import { Check, X, Link2, Unlink, AlertTriangle, GripVertical } from 'lucide-react'
import ProgressRing from './ProgressRing.jsx'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import {
  useTrackers,
  toggleMilestone,
  removeMilestone,
  renameMilestone,
  reorderMilestones,
  addLinkedMilestone,
  relinkMilestone,
  projectPercent,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { projectPace } from '../utils/pace.js'
import { haptic } from '../utils/haptics.js'

// Project milestones are edited in place, native-app style: the whole row is a
// drag handle (long-press to pick up on touch, small-move on mouse), the title is
// a borderless input you tap to rename, the checkbox toggles a manual milestone,
// and linked milestones derive completion from their tracker's goal. Reorder
// persists through the store's reorderMilestones (rewrites `order`). A local
// working copy of the id order keeps the drag smooth; we sync from the store
// whenever it changes and no drag is in flight.

// Derive a linked milestone's completion from its tracker's goal (never stored).
function linkedStatus(m, trackers, entriesByTracker) {
  const linked = trackers.find((t) => t.uri === m.trackerUri)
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
  return { done, broken, sub }
}

// Borderless, tap-to-edit title. Commits on blur / Enter; local state so typing
// doesn't write through until committed. pointerDown stops propagating so editing
// (and text selection) never starts a row drag — the rest of the row drags.
function MilestoneTitle({ tracker, m, done }) {
  const [title, setTitle] = useState(m.title)
  useEffect(() => setTitle(m.title), [m.title])
  const commit = () => {
    const t = title.trim()
    if (t && t !== m.title) renameMilestone(tracker, m.id, t)
    else if (!t) setTitle(m.title)
  }
  return (
    <input
      className={`ms-title-input${done ? ' done' : ''}`}
      value={title}
      onChange={(e) => setTitle(e.target.value)}
      onBlur={commit}
      onKeyDown={(e) => e.key === 'Enter' && e.currentTarget.blur()}
      onPointerDown={(e) => e.stopPropagation()}
      maxLength={200}
      aria-label="Milestone title"
      placeholder="Milestone"
    />
  )
}

// Presentational row shared by the sortable list and the drag overlay. Only the
// GRIP is the drag activator (its own touch-action:none): touching the rest of
// the row scrolls the sheet normally, so a touch-drag can't fight the scroll —
// which used to scroll the sheet under the finger and drift the drag ghost.
const MilestoneRow = forwardRef(function MilestoneRow(
  { tracker, m, derived, dragging, overlay, listeners, attributes, setActivatorNodeRef, style },
  ref,
) {
  const linked = !!m.trackerUri
  const done = linked ? derived.done : !!m.done
  const broken = linked && derived.broken
  return (
    <div
      ref={ref}
      className={`ms-item${done ? ' done' : ''}${linked ? ' linked' : ''}${broken ? ' broken' : ''}${dragging ? ' dragging' : ''}${overlay ? ' overlay' : ''}`}
      style={style}
    >
      <button
        type="button"
        className="ms-grip"
        ref={setActivatorNodeRef}
        {...attributes}
        {...listeners}
        aria-label="Drag to reorder"
      >
        <GripVertical size={16} />
      </button>
      {linked ? (
        <span className={`ms-check derived${done ? ' done' : ''}`} aria-label={done ? 'Complete' : 'Incomplete'}>
          {broken ? <AlertTriangle size={13} /> : done ? <Check size={15} strokeWidth={3} /> : <Link2 size={13} />}
        </span>
      ) : (
        <button
          className={`ms-check${done ? ' done' : ''}`}
          onClick={() => toggleMilestone(tracker, m.id)}
          onPointerDown={(e) => e.stopPropagation()}
          aria-label="Toggle milestone"
        >
          <Check size={15} strokeWidth={3} />
        </button>
      )}
      <div className="grow" style={{ minWidth: 0 }}>
        <MilestoneTitle tracker={tracker} m={m} done={done} />
        {linked && <div className="tiny muted ms-sub">{derived.sub}</div>}
      </div>
      {linked && (
        <button
          className="btn btn-icon btn-ghost"
          onClick={() => relinkMilestone(tracker, m.id, null)}
          onPointerDown={(e) => e.stopPropagation()}
          aria-label="Unlink (convert to task)"
          title="Unlink"
        >
          <Unlink size={15} />
        </button>
      )}
      <button
        className="btn btn-icon btn-ghost danger-text"
        onClick={() => removeMilestone(tracker, m.id)}
        onPointerDown={(e) => e.stopPropagation()}
        aria-label="Remove milestone"
      >
        <X size={15} />
      </button>
    </div>
  )
})

function SortableMilestone({ tracker, m, derived }) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({ id: m.id })
  const style = { transform: CSS.Transform.toString(transform), transition, opacity: isDragging ? 0.4 : undefined }
  return (
    <MilestoneRow
      ref={setNodeRef}
      setActivatorNodeRef={setActivatorNodeRef}
      tracker={tracker}
      m={m}
      derived={derived}
      dragging={isDragging}
      listeners={listeners}
      attributes={attributes}
      style={style}
    />
  )
}

export default function ProjectDetail({ tracker }) {
  const { trackers, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const ms = v.milestones || []
  // Linked-aware weighted completion. Indeterminate (linked-but-unloaded) rows
  // keep the ring from painting a false 100%.
  const { percent, indeterminate } = projectPercent(tracker)
  const doneCount = projectMilestoneStatus(tracker).filter((r) => r.done).length
  const pace = projectPace({ startDate: v.startDate, targetDate: v.targetDate, actualPct: percent })

  const [linking, setLinking] = useState(false)
  useEffect(() => setLinking(false), [tracker.uri])

  // Local working copy of the id order so a drag reorders smoothly; persist on drop.
  const orderIds = ms.map((m) => m.id)
  const [items, setItems] = useState(orderIds)
  const [activeId, setActiveId] = useState(null)
  const itemsRef = useRef(items)
  itemsRef.current = items
  const orderSig = orderIds.join(',')
  useEffect(() => {
    if (!activeId) setItems(orderIds)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [orderSig])

  const sensors = useSensors(
    useSensor(PointerSensor, { activationConstraint: { distance: 6 } }),
    // Grip is a dedicated handle now, so no long press-and-hold is needed to
    // tell a drag from a scroll — a short delay just guards against a stray tap.
    useSensor(TouchSensor, { activationConstraint: { delay: 100, tolerance: 8 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  )

  const byId = new Map(ms.map((m) => [m.id, m]))
  const activeM = activeId ? byId.get(activeId) : null
  const linkedUris = ms.map((m) => m.trackerUri).filter(Boolean)
  const exclude = [tracker.uri, ...linkedUris]

  const derivedFor = (m) => (m.trackerUri ? linkedStatus(m, trackers, entriesByTracker) : null)

  function onDragEnd(e) {
    const { active, over } = e
    setActiveId(null)
    if (!over || active.id === over.id) return
    haptic('heavy')
    const prev = itemsRef.current
    const next = arrayMove(prev, prev.indexOf(active.id), prev.indexOf(over.id))
    setItems(next)
    reorderMilestones(tracker, next)
  }

  const addLinked = (picked) => {
    addLinkedMilestone(tracker, { trackerUri: picked.uri, title: picked.value?.name || 'Linked goal' })
    setLinking(false)
  }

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
      </div>

      {ms.length > 0 ? (
        <DndContext
          sensors={sensors}
          collisionDetection={closestCenter}
          onDragStart={(e) => {
            haptic('medium')
            setActiveId(e.active.id)
          }}
          onDragEnd={onDragEnd}
          onDragCancel={() => setActiveId(null)}
        >
          <SortableContext items={items} strategy={verticalListSortingStrategy}>
            <div className="ms-list">
              {items.map((id) => {
                const m = byId.get(id)
                if (!m) return null
                return <SortableMilestone key={id} tracker={tracker} m={m} derived={derivedFor(m)} />
              })}
            </div>
          </SortableContext>
          {/* Portal the overlay to <body>: dnd-kit positions it `fixed`, but the
              sheet panel carries a framer-motion transform, which would make
              `fixed` resolve against the sheet's box instead of the viewport —
              so the dragged row floated offset from the finger. Outside the
              sheet subtree there's no transformed ancestor, so it tracks the
              pointer correctly. */}
          {createPortal(
            <DragOverlay>
              {activeM ? <MilestoneRow tracker={tracker} m={activeM} derived={derivedFor(activeM)} overlay /> : null}
            </DragOverlay>,
            document.body,
          )}
        </DndContext>
      ) : (
        <div className="muted small">No milestones yet. Add one below.</div>
      )}

      <div className="stack" style={{ gap: 8 }}>
        <button type="button" className="chip chip-ghost" onClick={() => setLinking((o) => !o)} aria-expanded={linking}>
          <Link2 size={13} /> {linking ? 'Cancel link' : 'Link a tracker as a milestone'}
        </button>
        {linking && <LinkedTrackerPicker onPick={addLinked} excludeUris={exclude} />}
      </div>
    </div>
  )
}
