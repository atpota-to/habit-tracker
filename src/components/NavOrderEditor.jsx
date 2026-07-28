import { useEffect, useRef, useState, forwardRef } from 'react'
import {
  DndContext,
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
import Btn from './grain/Btn.jsx'

// Drag-to-reorder editor for the bottom tab bar (Settings → Tab bar), built on
// @dnd-kit/sortable. Each tab is a 2u row and the WHOLE row is the drag target;
// the grip on the right is just an affordance. The row being dragged carries the
// ink left edge (`.g-u--on`) — that is the whole lift, no floating card.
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
        <ul className="g-group">
          {items.map((key) => (
            <SortableRow key={key} id={key} />
          ))}
        </ul>
      </SortableContext>
      {!isDefault && (
        <div className="g-mt-3">
          <Btn size="sm" variant="quiet" onClick={() => savePreferences({ navOrder: DEFAULT_NAV_ORDER })}>
            Reset to default
          </Btn>
        </div>
      )}
    </DndContext>
  )
}

// A single sortable row — the whole element carries the drag listeners.
function SortableRow({ id }) {
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({ id })
  // Geometry only: dnd-kit's own translate + its reorder transition.
  const style = {
    transform: CSS.Transform.toString(transform),
    transition,
    ...(isDragging ? { position: 'relative', zIndex: 2 } : null),
  }
  return <RowBody tab={TABS[id]} ref={setNodeRef} style={style} dragging={isDragging} {...attributes} {...listeners} />
}

// Presentational row. A plain 2u row: icon, label, grip. The row IS the control
// — nothing is bolted on but the affordance telling you it moves.
const RowBody = forwardRef(function RowBody({ tab, dragging, ...rest }, ref) {
  if (!tab) return null
  const Icon = tab.Icon
  return (
    <li ref={ref} className={`g-u2 g-u--press${dragging ? ' g-u--on' : ''}`} {...rest}>
      <div className="g-row">
        <span className="g-row-icon">
          <Icon size={18} />
        </span>
        <span className="g-k g-grow g-trunc">
          <b>{tab.label}</b>
        </span>
        <span className="g-chev" aria-hidden="true">
          <GripVertical size={18} />
        </span>
      </div>
    </li>
  )
})
