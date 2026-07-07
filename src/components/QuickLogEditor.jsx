import { useState, useEffect, useRef } from 'react'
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
  defaultDropAnimationSideEffects,
} from '@dnd-kit/core'
import { SortableContext, useSortable, arrayMove, verticalListSortingStrategy, sortableKeyboardCoordinates } from '@dnd-kit/sortable'
import { CSS } from '@dnd-kit/utilities'
import { GripVertical, X, FolderPlus, Plus, Ungroup } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import { useTrackers, saveQuickLog } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { haptic } from '../utils/haptics.js'
import { substrateOf } from '../constants/kinds.js'
import { formatStored } from '../utils/scale.js'
import {
  normalizeQuickLog,
  resolveLayout,
  resolveTap,
  tapOptions,
  setUriSize,
  setTap,
  assignFolder,
  addFolder,
  updateFolder,
  ungroupFolder,
  stripUri,
} from '../utils/quicklog.js'

const keyOf = (it) => (it.type === 'folder' ? it.id : it.uri)
const noop = () => {}

// Keep the drop settle smooth: a clean decelerate (no library overshoot) and,
// crucially, hold the source row at its dragging opacity until the lifted copy
// finishes landing — otherwise the source snaps back to full opacity while the
// overlay is still animating in, which reads as a flicker/double-image.
const dropAnimation = {
  duration: 200,
  easing: 'cubic-bezier(0.2, 0, 0, 1)',
  sideEffects: defaultDropAnimationSideEffects({ styles: { active: { opacity: '0.4' } } }),
}

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  return `${p.op === 'add' ? '+' : ''}${formatStored(p.value || 0, scale)}${unit ? ` ${unit}` : ''}`
}

// The one-tap action picker for a square button — adapts to the tracker's
// substrate + input method: Number presets → which amount; Number toggle →
// done/missed; Time → start / stop the clock; List → open to write; Dataset →
// open to add a row; Project → next milestone. Time/List/Dataset/Project have a
// single fixed action (static label).
function OnTapControl({ tracker, item, onChange }) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const { options } = tapOptions(tracker, (p) => presetLabel(p, scale, v.unit))
  if (substrate === 'time' || substrate === 'project' || substrate === 'list' || substrate === 'dataset') {
    return <span className="qle-static">{options[0]?.label || 'Open'}</span>
  }
  if (options.length === 0) {
    return <span className="tiny muted">No presets yet. Add one in the tracker to log an amount in one tap.</span>
  }
  return (
    <select className="qle-select grow" value={resolveTap(tracker, item)} onChange={(e) => onChange(e.target.value)}>
      {options.map((o) => (
        <option key={o.value} value={o.value}>
          {o.label}
        </option>
      ))}
    </select>
  )
}

function Grip({ setActivatorNodeRef, attributes, listeners }) {
  return (
    <button ref={setActivatorNodeRef} className="qle-grip" aria-label="Drag to reorder" {...attributes} {...listeners}>
      <GripVertical size={18} />
    </button>
  )
}

// Presentational tracker row — the grip is the only drag handle so the inline
// size/on-tap/folder controls stay tappable.
function TrackerEditRow({ tracker, item, folders, folderId, onSize, onTap, onAssign, onRemove, grip, dragRef, dragStyle, dragging, overlay }) {
  return (
    <div ref={dragRef} style={dragStyle} className={`qle-row${dragging ? ' dragging' : ''}${overlay ? ' qle-overlay' : ''}`}>
      <div className="qle-row-head">
        {grip}
        <span className="qle-glyph">
          <TrackerGlyph icon={tracker.value?.icon} substrate={substrateOf(tracker)} size={16} />
        </span>
        <div className="qle-name truncate">{tracker.value?.name || 'Untitled'}</div>
        <button className="qle-remove" onClick={onRemove} aria-label="Remove from Quick Log">
          <X size={16} />
        </button>
      </div>

      <Segmented
        value={item.size}
        onChange={onSize}
        options={[
          { value: 'full', label: 'Full' },
          { value: 'square', label: 'Square' },
        ]}
      />

      {item.size === 'square' && (
        <div className="qle-field">
          <span className="qle-lab">On tap</span>
          <OnTapControl tracker={tracker} item={item} onChange={onTap} />
        </div>
      )}

      {folders.length > 0 && (
        <div className="qle-field">
          <span className="qle-lab">Folder</span>
          <select className="qle-select grow" value={folderId || ''} onChange={(e) => onAssign(e.target.value || null)}>
            <option value="">Top level</option>
            {folders.map((f) => (
              <option key={f.id} value={f.id}>
                {f.name || 'Folder'}
              </option>
            ))}
          </select>
        </div>
      )}
    </div>
  )
}

function SortableTrackerRow(props) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({ id: props.item.uri })
  const style = { transform: CSS.Transform.toString(transform), transition }
  const grip = <Grip setActivatorNodeRef={setActivatorNodeRef} attributes={attributes} listeners={listeners} />
  return <TrackerEditRow {...props} grip={grip} dragRef={setNodeRef} dragStyle={style} dragging={isDragging} />
}

function SortableFolder({ folder, folders, byUri, onFolder, rowHandlers }) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({ id: folder.id })
  const style = { transform: CSS.Transform.toString(transform), transition }
  const children = folder.items || []
  return (
    <div ref={setNodeRef} style={style} className={`qle-folder${isDragging ? ' dragging' : ''}`}>
      <div className="qle-folder-head">
        <Grip setActivatorNodeRef={setActivatorNodeRef} attributes={attributes} listeners={listeners} />
        <div className="qle-folder-emoji">
          <EmojiPicker value={folder.icon || ''} onChange={(val) => onFolder(folder.id, { icon: val || undefined })} kind="project" />
        </div>
        <input
          className="input grow"
          value={folder.name}
          onChange={(e) => onFolder(folder.id, { name: e.target.value })}
          placeholder="Folder name"
          maxLength={40}
        />
        <button className="qle-remove" onClick={() => onFolder(folder.id, null)} aria-label="Ungroup folder" title="Ungroup, keeps the trackers">
          <Ungroup size={16} />
        </button>
      </div>
      <div className="qle-folder-body">
        {children.length === 0 ? (
          <p className="tiny muted">Empty. Move trackers in with the “Folder” menu below.</p>
        ) : (
          <SortableContext items={children.map((c) => c.uri)} strategy={verticalListSortingStrategy}>
            {children.map((c) => {
              const t = byUri[c.uri]
              if (!t) return null
              return <SortableTrackerRow key={c.uri} item={c} tracker={t} folders={folders} folderId={folder.id} {...rowHandlers(c.uri)} />
            })}
          </SortableContext>
        )}
      </div>
    </div>
  )
}

export default function QuickLogEditor({ open, onClose }) {
  const { trackers, preferences } = useTrackers()
  const active = trackers.filter((t) => !t.value?.archivedAt)
  const byUri = Object.fromEntries(active.map((t) => [t.uri, t]))

  const [items, setItems] = useState([])
  const [removed, setRemoved] = useState([])
  const [newFolder, setNewFolder] = useState('')
  const [activeId, setActiveId] = useState(null)
  const itemsRef = useRef(items)
  itemsRef.current = items

  // Materialize the stored config into an explicit, reorderable list on open so
  // even not-yet-arranged trackers (shown as trailing rows) can be moved/sized.
  useEffect(() => {
    if (!open) return
    const config = normalizeQuickLog(preferences?.value?.quickLog)
    setItems(resolveLayout(config, active))
    setRemoved(config.removed.filter((u) => byUri[u]))
    setNewFolder('')
  }, [open])

  const sensors = useSensors(
    useSensor(PointerSensor, { activationConstraint: { distance: 6 } }),
    useSensor(TouchSensor, { activationConstraint: { delay: 180, tolerance: 8 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  )

  const folders = items.filter((it) => it.type === 'folder')
  const topIds = items.map(keyOf)

  // Which list an id belongs to: the top level, or a folder's id.
  const containerOf = (id) => {
    if (topIds.includes(id)) return 'top'
    const f = items.find((it) => it.type === 'folder' && (it.items || []).some((c) => c.uri === id))
    return f ? f.id : null
  }

  function onDragEnd(e) {
    const { active, over } = e
    setActiveId(null)
    if (!over || active.id === over.id) return
    const list = itemsRef.current
    const ca = containerOf(active.id)
    const co = containerOf(over.id)
    if (!ca || ca !== co) return // cross-list moves go through the Folder menu
    haptic('heavy')
    if (ca === 'top') {
      const from = list.findIndex((it) => keyOf(it) === active.id)
      const to = list.findIndex((it) => keyOf(it) === over.id)
      if (from !== -1 && to !== -1) setItems(arrayMove(list, from, to))
    } else {
      setItems(
        list.map((it) => {
          if (it.type !== 'folder' || it.id !== ca) return it
          const kids = it.items || []
          const from = kids.findIndex((c) => c.uri === active.id)
          const to = kids.findIndex((c) => c.uri === over.id)
          return from === -1 || to === -1 ? it : { ...it, items: arrayMove(kids, from, to) }
        }),
      )
    }
  }

  // Per-row control handlers, closing over the current items.
  const rowHandlers = (uri) => ({
    onSize: (size) => setItems(setUriSize(itemsRef.current, uri, size)),
    onTap: (tap) => setItems(setTap(itemsRef.current, uri, tap)),
    onAssign: (fid) => setItems(assignFolder(itemsRef.current, uri, fid)),
    onRemove: () => {
      setItems(stripUri(itemsRef.current, uri))
      setRemoved((r) => (r.includes(uri) ? r : [...r, uri]))
    },
  })
  // Folder header edits; patch === null means ungroup.
  const onFolder = (id, patch) => setItems(patch === null ? ungroupFolder(itemsRef.current, id) : updateFolder(itemsRef.current, id, patch))

  const repin = (uri) => {
    setRemoved((r) => r.filter((u) => u !== uri))
    setItems((its) => [...its, { type: 'tracker', uri, size: 'full' }])
  }
  const createFolder = () => {
    const { items: next } = addFolder(items, newFolder)
    setItems(next)
    setNewFolder('')
  }
  const save = () => {
    saveQuickLog({ items, removed })
    pushToast('Quick Log layout saved', 'success')
    onClose()
  }

  const footer = (
    <>
      <button className="btn btn-ghost grow" onClick={onClose}>
        Cancel
      </button>
      <button className="btn btn-primary grow" onClick={save}>
        Save layout
      </button>
    </>
  )

  // Resolve what's being dragged into a faithful descriptor so the DragOverlay
  // renders a pixel-match copy of the source (top-level tracker, folder, or a
  // tracker nested in a folder) — no shape-swap 'pop' on lift or landing.
  const dragged = (() => {
    if (!activeId) return null
    const top = items.find((it) => keyOf(it) === activeId)
    if (top?.type === 'folder') return { kind: 'folder', folder: top }
    if (top?.type === 'tracker') return { kind: 'tracker', item: top, tracker: byUri[top.uri], folderId: null }
    for (const f of folders) {
      const child = (f.items || []).find((c) => c.uri === activeId)
      if (child) return { kind: 'tracker', item: child, tracker: byUri[child.uri], folderId: f.id }
    }
    return null
  })()

  return (
    <Sheet open={open} onClose={onClose} title="Customize Quick Log" footer={footer}>
      <div className="stack gap-16">
        <p className="tiny muted qle-intro">
          Drag the handle to reorder, then size each button: <strong>Full</strong> is a status row with inputs;{' '}
          <strong>Square</strong> logs in one tap. Group squares into folders to save space.
        </p>

        <DndContext sensors={sensors} collisionDetection={closestCenter} onDragStart={(e) => { haptic('medium'); setActiveId(e.active.id) }} onDragEnd={onDragEnd} onDragCancel={() => setActiveId(null)}>
          <SortableContext items={topIds} strategy={verticalListSortingStrategy}>
            <div className="qle-list">
              {items.map((it) => {
                if (it.type === 'folder') {
                  return <SortableFolder key={it.id} folder={it} folders={folders} byUri={byUri} onFolder={onFolder} rowHandlers={rowHandlers} />
                }
                const t = byUri[it.uri]
                if (!t) return null
                return <SortableTrackerRow key={it.uri} item={it} tracker={t} folders={folders} folderId={null} {...rowHandlers(it.uri)} />
              })}
            </div>
          </SortableContext>
          {createPortal(
          <DragOverlay dropAnimation={dropAnimation}>
            {dragged?.kind === 'folder' ? (
              <div className="qle-folder qle-overlay">
                <div className="qle-folder-head">
                  <span className="qle-grip">
                    <GripVertical size={18} />
                  </span>
                  <span className="qle-glyph">
                    {dragged.folder.icon ? <span className="glyph-emoji" style={{ fontSize: 16 }}>{dragged.folder.icon}</span> : null}
                  </span>
                  <div className="qle-name truncate">{dragged.folder.name || 'Folder'}</div>
                </div>
              </div>
            ) : dragged?.kind === 'tracker' && dragged.tracker ? (
              <TrackerEditRow
                tracker={dragged.tracker}
                item={dragged.item}
                folders={folders}
                folderId={dragged.folderId}
                onSize={noop}
                onTap={noop}
                onAssign={noop}
                onRemove={noop}
                grip={
                  <span className="qle-grip">
                    <GripVertical size={18} />
                  </span>
                }
                overlay
              />
            ) : null}
          </DragOverlay>,
          document.body,
          )}
        </DndContext>

        <div className="qle-newfolder">
          <input
            className="input grow"
            value={newFolder}
            onChange={(e) => setNewFolder(e.target.value)}
            placeholder="New folder name"
            maxLength={40}
            onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), createFolder())}
          />
          <button className="btn" onClick={createFolder} aria-label="Add folder">
            <FolderPlus size={16} /> Add folder
          </button>
        </div>

        {removed.length > 0 && (
          <div className="field">
            <label>Hidden from Quick Log</label>
            <div className="row wrap" style={{ gap: 8 }}>
              {removed.map((uri) => {
                const t = byUri[uri]
                if (!t) return null
                return (
                  <button key={uri} className="chip chip-ghost" onClick={() => repin(uri)}>
                    <span className="chip-glyph">
                      <TrackerGlyph icon={t.value?.icon} substrate={substrateOf(t)} size={13} />
                    </span>
                    <span className="truncate">{t.value?.name || 'Untitled'}</span>
                    <Plus size={12} strokeWidth={3} />
                  </button>
                )
              })}
            </div>
          </div>
        )}
      </div>
    </Sheet>
  )
}
