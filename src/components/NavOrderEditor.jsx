import { useEffect, useRef, useState, forwardRef } from 'react'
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
import { GripVertical } from 'lucide-react'
import { TABS, displayOrder, canonicalOrder, toCanonical, DEFAULT_NAV_ORDER } from '../utils/navConfig.js'
import { getHand } from '../utils/hand.js'
import { useTrackers, savePreferences } from '../state/trackerStore.js'
import { haptic } from '../utils/haptics.js'

// Drag-to-reorder editor for the bottom tab bar (Settings → Tab bar), built on
// @dnd-kit/sortable. The whole row is the drag target; the grip on the right is
// just an affordance. Reordering animates, and a DragOverlay lifts the active
// row for feedback.
//
// The list is shown in the same order as the live bottom bar (WYSIWYG), so what
// you drag is what you get. On drop we un-mirror back to the canonical
// right-hand frame (see navConfig) and persist through the offline-first store.
export default function NavOrderEditor() {
  const { preferences } = useTrackers()
  const prefs = preferences?.value
  const hand = prefs?.hand || getHand()
  const order = displayOrder(prefs?.navOrder, hand)

  // Local working copy so a drag reorders smoothly without hammering the store;
  // we only persist on drop. Re-sync from the store whenever it changes and no
  // drag is in flight (e.g. a hand switch mirrors the list).
  const [items, setItems] = useState(order)
  const [activeKey, setActiveKey] = useState(null)
  const itemsRef = useRef(items)
  itemsRef.current = items

  const orderSig = order.join(',')
  useEffect(() => {
    if (!activeKey) setItems(order)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [orderSig])

  const sensors = useSensors(
    // Mouse: a small movement starts the drag (so clicks still feel like clicks).
    useSensor(PointerSensor, { activationConstraint: { distance: 6 } }),
    // Touch: press-and-hold to grab, leaving a plain swipe free to scroll the page.
    useSensor(TouchSensor, { activationConstraint: { delay: 180, tolerance: 8 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  )

  function onDragStart(e) {
    haptic('medium')
    setActiveKey(e.active.id)
  }
  function onDragEnd(e) {
    const { active, over } = e
    setActiveKey(null)
    if (!over || active.id === over.id) return
    haptic('heavy')
    const prev = itemsRef.current
    const next = arrayMove(prev, prev.indexOf(active.id), prev.indexOf(over.id))
    setItems(next)
    savePreferences({ navOrder: toCanonical(next, hand) })
  }
  function onDragCancel() {
    setActiveKey(null)
  }

  const isDefault = canonicalOrder(prefs?.navOrder).join(',') === DEFAULT_NAV_ORDER.join(',')

  return (
    <DndContext
      sensors={sensors}
      collisionDetection={closestCenter}
      onDragStart={onDragStart}
      onDragEnd={onDragEnd}
      onDragCancel={onDragCancel}
    >
      <SortableContext items={items} strategy={verticalListSortingStrategy}>
        <ul className="nav-order">
          {items.map((key) => (
            <SortableRow key={key} id={key} />
          ))}
        </ul>
      </SortableContext>
      {/* Floating copy that follows the pointer while dragging — the lift
          feedback. Portaled to <body>: dnd-kit positions it `fixed`, and a page
          transform (the RoutedPages pan / any sheet) would otherwise make
          `fixed` resolve against that transformed box, offsetting the drag from
          the finger. */}
      {createPortal(
        <DragOverlay>{activeKey ? <RowBody tab={TABS[activeKey]} overlay /> : null}</DragOverlay>,
        document.body,
      )}
      {!isDefault && (
        <div className="nav-order-reset">
          <button type="button" className="btn-link" onClick={() => savePreferences({ navOrder: DEFAULT_NAV_ORDER })}>
            Reset to default
          </button>
        </div>
      )}
    </DndContext>
  )
}

// A single sortable row — the whole element carries the drag listeners.
function SortableRow({ id }) {
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({ id })
  const style = {
    transform: CSS.Transform.toString(transform),
    transition,
  }
  return (
    <RowBody
      tab={TABS[id]}
      ref={setNodeRef}
      style={style}
      dragging={isDragging}
      {...attributes}
      {...listeners}
    />
  )
}

// Presentational row, shared by the sortable list items and the drag overlay.
const RowBody = forwardRef(function RowBody({ tab, dragging, overlay, ...rest }, ref) {
  if (!tab) return null
  const Icon = tab.Icon
  return (
    <li
      ref={ref}
      className={`nav-order-row${dragging ? ' dragging' : ''}${overlay ? ' overlay' : ''}`}
      {...rest}
    >
      <Icon size={18} className="muted" />
      <span className="grow">{tab.label}</span>
      <GripVertical size={18} className="nav-order-handle" aria-hidden="true" />
    </li>
  )
})
