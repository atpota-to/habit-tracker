import { useState, useEffect } from 'react'
import { ChevronUp, ChevronDown, X, FolderPlus, Folder, Plus, Ungroup } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import { useTrackers, saveQuickLog } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { formatStored } from '../utils/scale.js'
import {
  normalizeQuickLog,
  resolveLayout,
  moveTop,
  moveChild,
  setUriSize,
  setPresetId,
  assignFolder,
  addFolder,
  updateFolder,
  ungroupFolder,
  stripUri,
} from '../utils/quicklog.js'

function presetLabel(p, scale, unit) {
  if (p.label) return p.label
  return `${p.op === 'add' ? '+' : ''}${formatStored(p.value || 0, scale)}${unit ? ` ${unit}` : ''}`
}

// One-tap preset chooser: which preset a square button logs (numeric trackers).
function PresetSelect({ tracker, value, onChange }) {
  const v = tracker.value || {}
  const presets = v.presets || []
  if (presets.length === 0) {
    return <span className="tiny muted">Add presets in the tracker to log an amount in one tap.</span>
  }
  const scale = v.scale || 0
  return (
    <label className="qle-field">
      <span className="tiny muted">On tap</span>
      <select className="qle-select" value={value || presets[0].id} onChange={(e) => onChange(e.target.value)}>
        {presets.map((p) => (
          <option key={p.id} value={p.id}>
            {presetLabel(p, scale, v.unit)}
          </option>
        ))}
      </select>
    </label>
  )
}

function SizeToggle({ size, onChange }) {
  return (
    <Segmented
      value={size}
      onChange={onChange}
      options={[
        { value: 'full', label: 'Full' },
        { value: 'square', label: 'Square' },
      ]}
    />
  )
}

// A single tracker row inside the editor (top level or nested in a folder).
function TrackerEditRow({ tracker, item, index, count, onUp, onDown, onSize, onPreset, onRemove, folders, folderId, onAssign }) {
  const numeric = tracker.kind === 'target' || tracker.kind === 'average'
  return (
    <div className="qle-row">
      <div className="qle-reorder">
        <button className="btn btn-icon btn-ghost" onClick={onUp} disabled={index === 0} aria-label="Move up">
          <ChevronUp size={16} />
        </button>
        <button className="btn btn-icon btn-ghost" onClick={onDown} disabled={index === count - 1} aria-label="Move down">
          <ChevronDown size={16} />
        </button>
      </div>
      <span className="qle-glyph">
        <TrackerGlyph icon={tracker.value?.icon} kind={tracker.kind} size={16} />
      </span>
      <div className="qle-body">
        <div className="qle-name truncate">{tracker.value?.name || 'Untitled'}</div>
        <div className="qle-controls">
          <SizeToggle size={item.size} onChange={onSize} />
          <label className="qle-field">
            <span className="tiny muted">In</span>
            <select className="qle-select" value={folderId || ''} onChange={(e) => onAssign(e.target.value || null)}>
              <option value="">Top level</option>
              {folders.map((f) => (
                <option key={f.id} value={f.id}>
                  {f.name}
                </option>
              ))}
            </select>
          </label>
        </div>
        {item.size === 'square' && numeric && (
          <div className="qle-controls">
            <PresetSelect tracker={tracker} value={item.presetId} onChange={onPreset} />
          </div>
        )}
      </div>
      <button className="btn btn-icon btn-ghost" onClick={onRemove} aria-label="Unpin from Quick Log">
        <X size={16} />
      </button>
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

  // Materialize the stored config into an explicit, reorderable list on open so
  // even not-yet-arranged trackers (shown as trailing rows) can be moved/sized.
  useEffect(() => {
    if (!open) return
    const config = normalizeQuickLog(preferences?.value?.quickLog)
    setItems(resolveLayout(config, active))
    setRemoved(config.removed.filter((u) => byUri[u]))
    setNewFolder('')
  }, [open])

  const folders = items.filter((it) => it.type === 'folder')

  const unpin = (uri) => {
    setItems((its) => stripUri(its, uri))
    setRemoved((r) => (r.includes(uri) ? r : [...r, uri]))
  }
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
    pushToast('Quick Log layout saved')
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

  return (
    <Sheet open={open} onClose={onClose} title="Customize Quick Log" footer={footer}>
      <div className="stack gap-16">
        <p className="tiny muted">
          Reorder, resize, and group your one-tap log buttons. <strong>Full</strong> rows show status and inputs;{' '}
          <strong>Square</strong> buttons log in a single tap (a preset amount, a habit check, or the next milestone).
        </p>

        <div className="qle-list">
          {items.map((it, i) => {
            if (it.type === 'folder') {
              return (
                <div key={it.id} className="qle-folder">
                  <div className="qle-folder-head">
                    <div className="qle-reorder">
                      <button className="btn btn-icon btn-ghost" onClick={() => setItems(moveTop(items, i, -1))} disabled={i === 0} aria-label="Move up">
                        <ChevronUp size={16} />
                      </button>
                      <button
                        className="btn btn-icon btn-ghost"
                        onClick={() => setItems(moveTop(items, i, 1))}
                        disabled={i === items.length - 1}
                        aria-label="Move down"
                      >
                        <ChevronDown size={16} />
                      </button>
                    </div>
                    <span className="qle-glyph">
                      {it.icon ? <span className="glyph-emoji" style={{ fontSize: 16 }}>{it.icon}</span> : <Folder size={16} />}
                    </span>
                    <input
                      className="input grow"
                      value={it.name}
                      onChange={(e) => setItems(updateFolder(items, it.id, { name: e.target.value }))}
                      placeholder="Folder name"
                      maxLength={40}
                    />
                    <button className="btn btn-icon btn-ghost" onClick={() => setItems(ungroupFolder(items, it.id))} aria-label="Ungroup folder" title="Ungroup">
                      <Ungroup size={16} />
                    </button>
                  </div>
                  <div className="qle-folder-icon">
                    <EmojiPicker value={it.icon || ''} onChange={(val) => setItems(updateFolder(items, it.id, { icon: val || undefined }))} kind="project" />
                  </div>
                  <div className="qle-folder-body">
                    {(it.items || []).length === 0 && <p className="tiny muted">Empty — assign trackers to this folder with the “In” menu.</p>}
                    {(it.items || []).map((c, ci) => {
                      const t = byUri[c.uri]
                      if (!t) return null
                      return (
                        <TrackerEditRow
                          key={c.uri}
                          tracker={t}
                          item={c}
                          index={ci}
                          count={(it.items || []).length}
                          folders={folders}
                          folderId={it.id}
                          onUp={() => setItems(moveChild(items, it.id, ci, -1))}
                          onDown={() => setItems(moveChild(items, it.id, ci, 1))}
                          onSize={(size) => setItems(setUriSize(items, c.uri, size))}
                          onPreset={(pid) => setItems(setPresetId(items, c.uri, pid))}
                          onAssign={(fid) => setItems(assignFolder(items, c.uri, fid))}
                          onRemove={() => unpin(c.uri)}
                        />
                      )
                    })}
                  </div>
                </div>
              )
            }
            const t = byUri[it.uri]
            if (!t) return null
            return (
              <TrackerEditRow
                key={it.uri}
                tracker={t}
                item={it}
                index={i}
                count={items.length}
                folders={folders}
                folderId={null}
                onUp={() => setItems(moveTop(items, i, -1))}
                onDown={() => setItems(moveTop(items, i, 1))}
                onSize={(size) => setItems(setUriSize(items, it.uri, size))}
                onPreset={(pid) => setItems(setPresetId(items, it.uri, pid))}
                onAssign={(fid) => setItems(assignFolder(items, it.uri, fid))}
                onRemove={() => unpin(it.uri)}
              />
            )
          })}
        </div>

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
                      <TrackerGlyph icon={t.value?.icon} kind={t.kind} size={13} />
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
