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
import { X, Link2, Unlink, AlertTriangle, GripVertical } from 'lucide-react'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Chip from './grain/Chip.jsx'
import Section from './grain/Section.jsx'
import Progress from './grain/Progress.jsx'
import EmptyState from './grain/EmptyState.jsx'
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
import { cx } from '../utils/grain.js'

// Project milestones in Grain: THE ROW IS THE CHECKBOX. A manual milestone is a
// 2-unit row you tap to tick; its title cell is a bare input you tap to rename;
// a linked milestone derives completion from its tracker's goal (never stored)
// and reads as a disabled checkbox with the derived reading underneath. Reorder
// persists through the store's reorderMilestones (rewrites `order`). A local
// working copy of the id order keeps the drag smooth; we sync from the store
// whenever it changes and no drag is in flight.

// Derive a linked milestone's completion from its tracker's goal (never stored).
function linkedStatus(m, trackers, entriesByTracker) {
  const linked = trackers.find((t) => t.uri === m.trackerUri)
  const entries = linked ? (entriesByTracker[m.trackerUri] ?? null) : null
  const status = deriveGoalStatus(linked, entries)
  const indeterminate = !linked ? false : !!status.indeterminate
  const done = status.met === true
  const broken = !linked || (!indeterminate && status.met == null)
  const sub = broken
    ? linked
      ? 'Linked tracker has no goal. Unlink or set a goal'
      : 'Linked tracker missing. Unlink to keep as a task'
    : indeterminate
      ? 'Loading…'
      : `${linked?.value?.name || 'Linked'}${status.label ? ` · ${status.label}` : ''}`
  return { done, broken, sub }
}

// Borderless, tap-to-edit title. Commits on blur / Enter; local state so typing
// doesn't write through until committed. pointerDown stops propagating so editing
// (and text selection) never starts a row drag or flips the checkbox — the rest
// of the row does both.
function MilestoneTitle({ tracker, m }) {
  const [title, setTitle] = useState(m.title)
  useEffect(() => setTitle(m.title), [m.title])
  const commit = () => {
    const t = title.trim()
    if (t && t !== m.title) renameMilestone(tracker, m.id, t)
    else if (!t) setTitle(m.title)
  }
  return (
    <input
      className="g-jot-in"
      style={{ minHeight: 0, padding: 0, width: '100%' }}
      value={title}
      onChange={(e) => setTitle(e.target.value)}
      onBlur={commit}
      onClick={(e) => e.stopPropagation()}
      onKeyDown={(e) => {
        e.stopPropagation()
        if (e.key === 'Enter') e.currentTarget.blur()
      }}
      onPointerDown={(e) => e.stopPropagation()}
      maxLength={200}
      aria-label="Milestone title"
      placeholder="Milestone"
    />
  )
}

// Presentational row shared by the sortable list and the drag overlay. Only the
// GRIP is the drag activator: touching the rest of the row scrolls the sheet
// normally, so a touch-drag can't fight the scroll.
const MilestoneRow = forwardRef(function MilestoneRow(
  { tracker, m, derived, dragging, overlay, editing, listeners, attributes, setActivatorNodeRef, style },
  ref,
) {
  const linked = !!m.trackerUri
  const done = linked ? derived.done : !!m.done
  const broken = linked && derived.broken
  const toggle = () => {
    if (linked) return
    toggleMilestone(tracker, m.id)
  }
  return (
    <div
      ref={ref}
      className={cx('g-u2', 'g-check', !linked && 'g-u--press', overlay && 'g-u--top')}
      role="checkbox"
      aria-checked={done}
      aria-disabled={linked || undefined}
      aria-label={m.title || 'Milestone'}
      tabIndex={linked ? undefined : 0}
      onClick={linked ? undefined : toggle}
      onKeyDown={
        linked
          ? undefined
          : (e) => {
              if (e.target !== e.currentTarget) return
              if (e.key !== 'Enter' && e.key !== ' ') return
              e.preventDefault()
              toggle()
            }
      }
      style={{ ...style, opacity: dragging ? 0.4 : style?.opacity }}
    >
      <div className="g-row g-row--pe">
        {/* The grip is list-editing chrome, so it rides Edit list with the
            remove ✕ — a permanent handle on a row you open to read and tick
            indented every title ~50px off the sheet's shared label gutter. */}
        {editing && (
          <button
            type="button"
            className="g-btn g-btn--quiet g-btn--icon"
            ref={setActivatorNodeRef}
            {...attributes}
            {...listeners}
            onClick={(e) => e.stopPropagation()}
            aria-label="Drag to reorder"
          >
            <GripVertical size={16} />
          </button>
        )}
        {linked && (
          <span className="g-row-icon" aria-hidden="true">
            {broken ? <AlertTriangle size={14} /> : <Link2 size={14} />}
          </span>
        )}
        <span className="g-k g-k--stack g-grow" style={{ minWidth: 0 }}>
          <MilestoneTitle tracker={tracker} m={m} />
          {linked && <span className="g-sub g-trunc">{derived.sub}</span>}
        </span>
        {linked && (
          <Btn
            iconOnly
            size="sm"
            variant="quiet"
            icon={<Unlink size={15} />}
            ariaLabel="Unlink (convert to task)"
            onClick={(e) => {
              e.stopPropagation()
              relinkMilestone(tracker, m.id, null)
            }}
          />
        )}
        {/* Remove is only on screen in edit mode, and it is `--neg` when it is.
            A permanent ✕ sat 43px from the mark that COMPLETES the milestone —
            two adjacent 44px targets, one of them destructive and unconfirmed,
            wearing the same glyph as the sheet's own close button. */}
        {editing && (
          <Btn
            iconOnly
            size="sm"
            variant="danger"
            icon={<X size={15} />}
            ariaLabel={`Remove milestone: ${m.title || 'untitled'}`}
            onClick={(e) => {
              e.stopPropagation()
              removeMilestone(tracker, m.id)
            }}
          />
        )}
        <span className="g-toggle-mark" aria-hidden="true" />
      </div>
    </div>
  )
})

function SortableMilestone({ tracker, m, derived, editing }) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({
    id: m.id,
  })
  const style = { transform: CSS.Transform.toString(transform), transition }
  return (
    <MilestoneRow
      ref={setNodeRef}
      setActivatorNodeRef={setActivatorNodeRef}
      tracker={tracker}
      m={m}
      derived={derived}
      editing={editing}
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
  // keep the bar from painting a false 100%.
  const { percent, indeterminate } = projectPercent(tracker)
  const doneCount = projectMilestoneStatus(tracker).filter((r) => r.done).length
  const pace = projectPace({
    startDate: v.startDate,
    targetDate: v.targetDate,
    actualPct: percent,
  })

  const [linking, setLinking] = useState(false)
  const [editing, setEditing] = useState(false)
  useEffect(() => {
    setLinking(false)
    setEditing(false)
  }, [tracker.uri])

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
    // Grip is a dedicated handle, so no long press-and-hold is needed to tell a
    // drag from a scroll — a short delay just guards against a stray tap.
    useSensor(TouchSensor, {
      activationConstraint: { delay: 100, tolerance: 8 },
    }),
    useSensor(KeyboardSensor, {
      coordinateGetter: sortableKeyboardCoordinates,
    }),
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
    addLinkedMilestone(tracker, {
      trackerUri: picked.uri,
      title: picked.value?.name || 'Linked goal',
    })
    setLinking(false)
  }

  return (
    <div className="g-stack">
      {/* ONE progress row. "2 of 4 done" was said five times in the top 240px of
          this sheet — the head subtitle, then done/total/to go as three stat
          rows, then this percentage, plus a "linked 0" exposing internal
          vocabulary with nothing in it. The head keeps the count; this row is
          the derived percentage, which is why it reads in the accent. */}
      <Group>
        <Progress
          label="Complete"
          value={indeterminate ? 0 : Math.round(percent * 100)}
          max={100}
          format={(val) => (indeterminate ? '—' : `${val}%`)}
          aria-label={`Complete — ${doneCount} of ${ms.length} milestones`}
        />
        {pace.hasPace && !indeterminate && (
          <Row
            units={1}
            label="Pace"
            value={pace.onPace ? 'On track' : 'Behind'}
            tone={pace.onPace ? 'accent' : 'quiet'}
          />
        )}
      </Group>

      {ms.length > 0 ? (
        <Section
          label="Milestones"
          action={
            <Btn size="sm" variant="quiet" aria-pressed={editing} onClick={() => setEditing((o) => !o)}>
              {editing ? 'Done' : 'Edit list'}
            </Btn>
          }
        >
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
              <Group>
                {items.map((id) => {
                  const m = byId.get(id)
                  if (!m) return null
                  return (
                    <SortableMilestone key={id} tracker={tracker} m={m} derived={derivedFor(m)} editing={editing} />
                  )
                })}
              </Group>
            </SortableContext>
            {/* Portal the overlay to <body>: dnd-kit positions it `fixed`, but the
              sheet panel carries a framer-motion transform, which would make
              `fixed` resolve against the sheet's box instead of the viewport. */}
            {createPortal(
              <DragOverlay>
                {activeM ? (
                  <MilestoneRow tracker={tracker} m={activeM} derived={derivedFor(activeM)} editing={editing} overlay />
                ) : null}
              </DragOverlay>,
              document.body,
            )}
          </DndContext>
        </Section>
      ) : (
        <EmptyState bare>No milestones yet. Add one below, or link a goal-carrying tracker.</EmptyState>
      )}

      <Section label="Link">
        <Chip ghost onClick={() => setLinking((o) => !o)} aria-expanded={linking} icon={<Link2 size={13} />}>
          {linking ? 'Cancel link' : 'Link a tracker as a milestone'}
        </Chip>
        {linking && <LinkedTrackerPicker onPick={addLinked} excludeUris={exclude} owner={tracker} />}
      </Section>
    </div>
  )
}
