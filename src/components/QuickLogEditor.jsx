import { useState, useEffect, useRef } from 'react'
import {
  DndContext,
  PointerSensor,
  TouchSensor,
  KeyboardSensor,
  useSensor,
  useSensors,
  closestCenter,
} from '@dnd-kit/core'
import { SortableContext, useSortable, arrayMove, verticalListSortingStrategy, sortableKeyboardCoordinates } from '@dnd-kit/sortable'
import { CSS } from '@dnd-kit/utilities'
import { GripVertical, X, FolderPlus, Plus, Ungroup } from 'lucide-react'
import Sheet from './Sheet.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import Section from './grain/Section.jsx'
import Toggle from './grain/Toggle.jsx'
import Select from './grain/Select.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Glyph from './grain/Glyph.jsx'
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

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  return `${p.op === 'add' ? '+' : ''}${formatStored(p.value || 0, scale)}${unit ? ` ${unit}` : ''}`
}

// The drag handle. It looks like a 18px grip but the box a finger lands on is a
// full 44px icon button — where the ink and the target disagree, pad the target.
function Grip({ setActivatorNodeRef, attributes, listeners }) {
  return (
    <button
      ref={setActivatorNodeRef}
      type="button"
      className="g-btn g-btn--quiet g-btn--icon"
      aria-label="Drag to reorder"
      {...attributes}
      {...listeners}
    >
      <GripVertical size={18} />
    </button>
  )
}

// The one-tap action and folder assignment are FIELDS (label above, bordered
// control below), not 2u rows: a 56px .g-select inside a fixed .g-u2 landed its
// own border exactly on the row's hairlines with zero air. The control's border
// is the structure; the wrapper only pays the rhythm around it.
function SelectRow({ label, value, onChange, options }) {
  return (
    <div style={{ padding: 'var(--sp-3) 0' }}>
      <Select label={label} value={value} onChange={onChange} options={options} />
    </div>
  )
}

// The one-tap action picker — adapts to the tracker's substrate + input method:
// Number presets → which amount; Number toggle → done/missed; Time → start/stop
// the clock; List → open to write; Dataset → open to add a row; Project → next
// milestone. Time/List/Dataset/Project have a single fixed action, so they read
// as a plain value rather than a control.
function OnTapRow({ tracker, item, onChange }) {
  const substrate = substrateOf(tracker)
  const v = tracker.value || {}
  const scale = v.scale || 0
  const { options } = tapOptions(tracker, (p) => presetLabel(p, scale, v.unit))
  if (substrate === 'time' || substrate === 'project' || substrate === 'list' || substrate === 'dataset') {
    return (
      <div className="g-u">
        <div className="g-row">
          <span className="g-k g-nowrap">On tap</span>
          <span className="g-v g-trunc">{options[0]?.label || 'Open'}</span>
        </div>
      </div>
    )
  }
  if (options.length === 0) {
    return (
      <div className="g-u2">
        <div className="g-row">
          <span className="g-k">Add a preset to this tracker to log an amount in one tap.</span>
        </div>
      </div>
    )
  }
  return <SelectRow label="On tap" value={resolveTap(tracker, item)} onChange={onChange} options={options} />
}

// Presentational tracker block — the grip is the only drag handle so the inline
// size / on-tap / folder controls stay tappable.
function TrackerEditRows({ tracker, item, folders, folderId, onSize, onTap, onAssign, onRemove, grip, dragRef, dragStyle }) {
  return (
    <div ref={dragRef} style={dragStyle}>
      <div className="g-u2">
        <div className="g-row g-row--pe">
          {grip}
          {tracker.value?.icon ? <Glyph icon={tracker.value.icon} size={20} /> : null}
          <span className="g-k g-grow g-trunc">
            <b>{tracker.value?.name || 'Untitled'}</b>
          </span>
          <Btn iconOnly variant="quiet" icon={<X size={16} />} ariaLabel="Remove from Quick Log" onClick={onRemove} />
        </div>
      </div>

      {/* THE ROW IS THE CONTROL. A 2u segmented control inside a 2u row put its
          own border exactly on the row's hairlines and ran to the page edge; a
          two-way choice is a row that flips. */}
      <Toggle
        label="One-tap row"
        sub="Save it in one press"
        checked={item.size === 'square'}
        onChange={(next) => onSize(next ? 'square' : 'full')}
        onLabel="On"
        offLabel="Off"
      />

      {item.size === 'square' && <OnTapRow tracker={tracker} item={item} onChange={onTap} />}

      {folders.length > 0 && (
        <SelectRow
          label="Folder"
          value={folderId || ''}
          onChange={(val) => onAssign(val || null)}
          options={[{ value: '', label: 'Top level' }, ...folders.map((f) => ({ value: f.id, label: f.name || 'Folder' }))]}
        />
      )}
    </div>
  )
}

function SortableTrackerRow(props) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition } = useSortable({ id: props.item.uri })
  const style = { transform: CSS.Transform.toString(transform), transition }
  const grip = <Grip setActivatorNodeRef={setActivatorNodeRef} attributes={attributes} listeners={listeners} />
  return <TrackerEditRows {...props} grip={grip} dragRef={setNodeRef} dragStyle={style} />
}

function SortableFolder({ folder, folders, byUri, onFolder, rowHandlers }) {
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition } = useSortable({ id: folder.id })
  const style = { transform: CSS.Transform.toString(transform), transition }
  const children = folder.items || []
  return (
    <div ref={setNodeRef} style={style}>
      {/* A bordered .g-input inside a fixed .g-u2 stacked its border on the
          row's hairlines; the inline block lets the input's own border carry
          the structure (same shape as TimeInputConfig's add-category line). */}
      <div className="g-inline" style={{ padding: 'var(--sp-3) 0' }}>
        <Grip setActivatorNodeRef={setActivatorNodeRef} attributes={attributes} listeners={listeners} />
        <EmojiPicker
          value={folder.icon || ''}
          onChange={(val) => onFolder(folder.id, { icon: val || undefined })}
          kind="project"
          suggestFrom={folder.name}
        />
        <input
          className="g-input g-grow"
          value={folder.name}
          onChange={(e) => onFolder(folder.id, { name: e.target.value })}
          placeholder="Folder name"
          maxLength={40}
          aria-label="Folder name"
        />
        <Btn
          iconOnly
          variant="quiet"
          icon={<Ungroup size={16} />}
          ariaLabel="Ungroup folder"
          title="Ungroup, keeps the trackers"
          onClick={() => onFolder(folder.id, null)}
        />
      </div>
      <div style={{ paddingLeft: 'var(--sp-4)' }}>
        {children.length === 0 ? (
          <div className="g-u">
            <div className="g-row">
              <span className="g-k g-trunc">Empty. Move trackers in with the Folder row below.</span>
            </div>
          </div>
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
    const { active: dragged, over } = e
    if (!over || dragged.id === over.id) return
    const list = itemsRef.current
    const ca = containerOf(dragged.id)
    const co = containerOf(over.id)
    if (!ca || ca !== co) return // cross-list moves go through the Folder row
    haptic('heavy')
    if (ca === 'top') {
      const from = list.findIndex((it) => keyOf(it) === dragged.id)
      const to = list.findIndex((it) => keyOf(it) === over.id)
      if (from !== -1 && to !== -1) setItems(arrayMove(list, from, to))
    } else {
      setItems(
        list.map((it) => {
          if (it.type !== 'folder' || it.id !== ca) return it
          const kids = it.items || []
          const from = kids.findIndex((c) => c.uri === dragged.id)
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

  // One footer ROW, not two stacked blocks: two full-width buttons made the
  // sticky footer 4u and put Cancel at the thumb. Only the primary grows —
  // a dismissal at equal width competed with the save.
  const footer = (
    <div className="g-inline">
      <Btn variant="quiet" onClick={onClose}>
        Cancel
      </Btn>
      <Btn className="g-grow" variant="primary" onClick={save}>
        Save layout
      </Btn>
    </div>
  )

  return (
    <Sheet open={open} onClose={onClose} title="Customize Quick Log" footer={footer}>
      <p className="g-lede">
        Drag the handle to reorder. A <b>one-tap</b> row saves in a single press; otherwise the row carries the
        tracker&apos;s own control. Group rows into folders to keep the sheet short.
      </p>

      <Section label="Arrangement">
        <DndContext
          sensors={sensors}
          collisionDetection={closestCenter}
          onDragStart={() => haptic('medium')}
          onDragEnd={onDragEnd}
        >
          <SortableContext items={topIds} strategy={verticalListSortingStrategy}>
            <div className="g-group">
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
        </DndContext>
      </Section>

      <Section label="New folder">
        {/* Same shape as TimeInputConfig's add-category line: the input's own
            border is the structure, no row hairlines around it. */}
        <div className="g-inline g-mt-3">
          <input
            className="g-input g-grow"
            value={newFolder}
            onChange={(e) => setNewFolder(e.target.value)}
            placeholder="New folder name"
            maxLength={40}
            aria-label="New folder name"
            onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), createFolder())}
          />
          <Btn icon={<FolderPlus size={16} />} onClick={createFolder}>
            Add
          </Btn>
        </div>
      </Section>

      {removed.length > 0 && (
        <Section label="Hidden from Quick Log">
          <ChipStrip>
            {removed.map((uri) => {
              const t = byUri[uri]
              if (!t) return null
              return (
                <Chip key={uri} ghost icon={<Plus size={12} strokeWidth={3} />} onClick={() => repin(uri)}>
                  {t.value?.name || 'Untitled'}
                </Chip>
              )
            })}
          </ChipStrip>
        </Section>
      )}
    </Sheet>
  )
}
