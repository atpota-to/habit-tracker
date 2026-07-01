import { useEffect, useRef, useState } from 'react'
import { GripVertical } from 'lucide-react'
import { TABS, displayOrder, canonicalOrder, toCanonical, DEFAULT_NAV_ORDER } from '../utils/navConfig.js'
import { getHand } from '../utils/hand.js'
import { useTrackers, savePreferences } from '../state/trackerStore.js'

// Drag-to-reorder editor for the bottom tab bar. Dependency-free pointer DnD
// (works for touch + mouse), matching the app's other custom controls.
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
  const [dragKey, setDragKey] = useState(null)
  const dragKeyRef = useRef(null)
  const itemsRef = useRef(items)
  const listRef = useRef(null)
  itemsRef.current = items

  const orderSig = order.join(',')
  useEffect(() => {
    if (!dragKeyRef.current) setItems(order)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [orderSig])

  // Which row index the pointer sits over, by comparing against row midpoints.
  function indexForY(y) {
    // Only the draggable tab rows count — skip the trailing reset control.
    const kids = listRef.current ? [...listRef.current.querySelectorAll('.nav-order-row')] : []
    for (let i = 0; i < kids.length; i++) {
      const r = kids[i].getBoundingClientRect()
      if (y < r.top + r.height / 2) return i
    }
    return kids.length - 1
  }

  function onPointerDown(e, key) {
    // Capture so move/up keep flowing to this handle even off-element.
    try {
      e.currentTarget.setPointerCapture(e.pointerId)
    } catch {}
    dragKeyRef.current = key
    setDragKey(key)
  }

  function onPointerMove(e) {
    if (!dragKeyRef.current) return
    const target = indexForY(e.clientY)
    setItems((prev) => {
      const from = prev.indexOf(dragKeyRef.current)
      if (from < 0 || from === target) return prev
      const next = [...prev]
      next.splice(from, 1)
      next.splice(target, 0, dragKeyRef.current)
      return next
    })
  }

  function onPointerUp(e) {
    if (!dragKeyRef.current) return
    try {
      e.currentTarget.releasePointerCapture(e.pointerId)
    } catch {}
    dragKeyRef.current = null
    setDragKey(null)
    savePreferences({ navOrder: toCanonical(itemsRef.current, hand) })
  }

  const isDefault = canonicalOrder(prefs?.navOrder).join(',') === DEFAULT_NAV_ORDER.join(',')
  function resetOrder() {
    savePreferences({ navOrder: DEFAULT_NAV_ORDER })
  }

  return (
    <ul className="nav-order" ref={listRef}>
      {items.map((key) => {
        const t = TABS[key]
        if (!t) return null
        const Icon = t.Icon
        return (
          <li key={key} className={`nav-order-row${dragKey === key ? ' dragging' : ''}`}>
            <button
              type="button"
              className="nav-order-handle"
              aria-label={`Drag to reorder ${t.label}`}
              onPointerDown={(e) => onPointerDown(e, key)}
              onPointerMove={onPointerMove}
              onPointerUp={onPointerUp}
              onPointerCancel={onPointerUp}
            >
              <GripVertical size={18} />
            </button>
            <Icon size={18} className="muted" />
            <span className="grow">{t.label}</span>
          </li>
        )
      })}
      {!isDefault && (
        <li className="nav-order-reset">
          <button type="button" className="btn-link" onClick={resetOrder}>
            Reset to default
          </button>
        </li>
      )}
    </ul>
  )
}
