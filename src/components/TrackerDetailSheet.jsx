import { useState, useEffect } from 'react'
import { Check, Plus, Trash2, Archive, FolderPlus, Copy, Zap, History, Pencil, Download } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import GoalSettings from './GoalSettings.jsx'
import NumberConfigSettings from './NumberConfigSettings.jsx'
import ListConfigSettings from './ListConfigSettings.jsx'
import StructuredSchemaSettings from './StructuredSchemaSettings.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import NumberDetail from './NumberDetail.jsx'
import ListDetail from './ListDetail.jsx'
import StructuredDetail from './StructuredDetail.jsx'
import ProjectDetail from './ProjectDetail.jsx'
import NumberEntryBar from './NumberEntryBar.jsx'
import ChoiceBar from './ChoiceBar.jsx'
import ShareSettings from './ShareSettings.jsx'
import EngagementSettings from './EngagementSettings.jsx'
import { SUBSTRATE_META, substrateStyle, substrateOf, inputMethodOf, isConnectable, usesDayRkey } from '../constants/kinds.js'
import {
  useTrackers,
  addMilestone,
  setVisibility,
  toggleArchive,
  deleteTracker,
  updateTracker,
  copyTracker,
  toggleFolderMember,
  setQuickLogMode,
  connectTracker,
  disconnectTracker,
  backfillConnectedTracker,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import { openFolder, openDetail, openHistory, openLogComposer, openFormComposer } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'

// The tracker detail sheet dispatches its body AND its footer entry bar by
// substrate (+ input method). The per-substrate bodies live in NumberDetail /
// ListDetail / StructuredDetail / ProjectDetail; the Number footer bar in
// NumberEntryBar; list/dataset write through their dedicated composer sheets.

// Footer for a Project: a quick "add a milestone" input (full builder lives in
// GoalSettings → ProjectMilestoneSettings).
function ProjectFooter({ tracker }) {
  const [msInput, setMsInput] = useState('')
  useEffect(() => setMsInput(''), [tracker.uri])
  const add = () => {
    const t = msInput.trim()
    if (!t) return
    addMilestone(tracker, t)
    setMsInput('')
  }
  return (
    <>
      <input
        className="input grow"
        placeholder="Add a milestone"
        value={msInput}
        onChange={(e) => setMsInput(e.target.value)}
        onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), add())}
      />
      <button className="btn btn-primary btn-lg" onClick={add} disabled={!msInput.trim()} aria-label="Add milestone">
        <Plus size={18} />
      </button>
    </>
  )
}

export default function TrackerDetailSheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  const [confirm, setConfirm] = useState(false)
  useEffect(() => setConfirm(false), [uri])

  const substrate = tracker ? substrateOf(tracker) : null
  const method = tracker ? inputMethodOf(tracker) : null
  const archivedTracker = !!tracker?.value?.archivedAt

  // ---- thumb-first bottom action bar (primary data entry) ----
  // Connected trackers are auto-tracked (read-only) and archived trackers are
  // retired (the store refuses their writes too) — no manual entry bar.
  let footer = null
  if (tracker && !hasConnection(tracker) && !archivedTracker) {
    if (substrate === 'number') {
      footer = <NumberEntryBar tracker={tracker} entries={entries} />
    } else if (substrate === 'list') {
      footer =
        method === 'choice' ? (
          <ChoiceBar tracker={tracker} />
        ) : (
          <button type="button" className="lb-compose-trigger grow" onClick={() => openLogComposer(tracker.uri)}>
            <Pencil size={16} />
            <span className="grow" style={{ textAlign: 'left' }}>
              Write an entry…
            </span>
          </button>
        )
    } else if (substrate === 'dataset') {
      footer = (
        <button type="button" className="lb-compose-trigger grow" onClick={() => openFormComposer(tracker.uri)}>
          <Plus size={16} />
          <span className="grow" style={{ textAlign: 'left' }}>
            Add a row…
          </span>
        </button>
      )
    } else if (substrate === 'project') {
      footer = <ProjectFooter tracker={tracker} />
    }
  }

  const meta = substrate ? SUBSTRATE_META[substrate] || SUBSTRATE_META.number : null

  // Compact sheet header: glyph + name + type + visibility, all in one row so the
  // detail body starts higher (replaces the old standalone .detail-hero block).
  const header = tracker ? (
    <div className="detail-head" style={substrateStyle(substrate)}>
      <div className="tcard-icon">
        <TrackerGlyph icon={tracker.value?.icon} substrate={substrate} size={20} />
      </div>
      <div className="grow detail-head-text">
        <div className="detail-head-name">{tracker.value?.name || 'Tracker'}</div>
        <div className="detail-head-kind">
          <span>{meta?.label}</span>
          <span
            className={`vis-dot${tracker.value?.visibility === 'public' ? ' public' : ''}`}
            title={tracker.value?.visibility === 'public' ? 'Public' : 'Unlisted'}
          />
        </div>
      </div>
    </div>
  ) : null

  // Slim status notes that used to sit under the hero — only rendered when present.
  const hasNotes =
    !!tracker &&
    (!!tracker.value?.description || !!tracker.value?.source?.uri || hasConnection(tracker) || archivedTracker)

  return (
    <Sheet open={open} onClose={onClose} title={tracker?.value?.name || 'Tracker'} header={header} footer={footer}>
      {tracker && (
        <div className="stack gap-16" style={substrateStyle(substrate)}>
          {hasNotes && (
            <div className="stack" style={{ gap: 4 }}>
              {tracker.value?.description && <div className="small secondary">{tracker.value.description}</div>}
              {tracker.value?.source?.uri && (
                <div className="tiny muted">
                  Copied from {tracker.value.source.handle ? `@${tracker.value.source.handle}` : 'another user'}
                </div>
              )}
              {hasConnection(tracker) && (
                <div className="conn-tag">
                  <Zap size={12} /> Auto-tracked from {tracker.value.connection.collection}
                </div>
              )}
              {archivedTracker && (
                <div className="tiny muted">
                  <Archive size={11} style={{ verticalAlign: -1, marginRight: 4 }} />
                  Archived — unarchive below to log again.
                </div>
              )}
            </div>
          )}

          {substrate === 'number' && <NumberDetail tracker={tracker} entries={entries} />}
          {substrate === 'list' && <ListDetail tracker={tracker} entries={entries} />}
          {substrate === 'dataset' && <StructuredDetail tracker={tracker} entries={entries} />}
          {substrate === 'project' && <ProjectDetail tracker={tracker} />}

          {usesDayRkey(tracker) && entries.length > 0 && (
            <button className="btn btn-block" onClick={() => openHistory(tracker.uri)}>
              <History size={16} /> View log history ({entries.length})
            </button>
          )}

          <TrackerSettings tracker={tracker} onClose={onClose} confirm={confirm} setConfirm={setConfirm} />
        </div>
      )}
    </Sheet>
  )
}

// Connect / edit / disconnect an auto-tracking source for a Number tracker.
function ConnectionSettings({ tracker }) {
  const connected = hasConnection(tracker)
  const scale = tracker.value?.scale || 0
  const conn = tracker.value?.connection
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(null)
  const [saving, setSaving] = useState(false)
  const [backfilling, setBackfilling] = useState(false)
  useEffect(() => {
    setEditing(false)
    setDraft(null)
  }, [tracker.uri])

  const save = async () => {
    const c = cleanConnection(draft)
    if (!c) {
      pushToast('Pick a collection to connect.')
      return
    }
    setSaving(true)
    try {
      await connectTracker(tracker, c)
      setEditing(false)
      pushToast('Connected — auto-tracking on.', 'success')
    } finally {
      setSaving(false)
    }
  }
  const remove = async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected — your logged data stays.', 'success')
  }
  const backfill = async () => {
    setBackfilling(true)
    try {
      const res = await backfillConnectedTracker(tracker)
      if (res?.ok) {
        pushToast(res.changed ? `Backfilled ${res.changed} day${res.changed === 1 ? '' : 's'}${res.capped ? ' (capped)' : ''}.` : 'Already up to date.', 'success')
      } else {
        pushToast('Backfill failed — try again.')
      }
    } finally {
      setBackfilling(false)
    }
  }

  return (
    <div className="field">
      <label>Auto-tracking</label>
      {connected && !editing && (
        <div className="stack" style={{ gap: 8 }}>
          <div className="conn-tag">
            <Zap size={12} /> {conn.collection}
            <span className="muted"> · {conn.metric || 'count'}</span>
          </div>
          <div className="row wrap" style={{ gap: 8 }}>
            <button className="btn" onClick={() => { setDraft({ ...conn }); setEditing(true) }}>
              Edit
            </button>
            <button className="btn" onClick={backfill} disabled={backfilling}>
              {backfilling ? 'Backfilling…' : conn.backfilledAt ? 'Re-backfill' : 'Backfill history'}
            </button>
            <button className="btn danger-text" onClick={remove}>
              Disconnect
            </button>
          </div>
          <p className="tiny muted">
            New days sync automatically when you open the app. <strong>Backfill history</strong> is a one-off import of your past{' '}
            {conn.collection.split('.').pop()} records from before you connected — it runs in the background and is flagged so it can be kept out of feeds.
            {conn.backfilledAt ? ' Last backfilled recently.' : ''}
          </p>
        </div>
      )}
      {!connected && !editing && (
        <button className="chip chip-ghost" onClick={() => { setDraft({ metric: 'count', dateField: 'createdAt' }); setEditing(true) }}>
          <Zap size={13} /> Connect a lexicon
        </button>
      )}
      {editing && (
        <div className="stack" style={{ gap: 12 }}>
          <ConnectionForm value={draft} onChange={setDraft} scale={scale} />
          <div className="row" style={{ gap: 8 }}>
            <button className="btn btn-ghost grow" onClick={() => setEditing(false)} disabled={saving}>
              Cancel
            </button>
            <button className="btn btn-primary grow" onClick={save} disabled={saving || !draft?.collection}>
              {saving ? 'Connecting…' : 'Connect'}
            </button>
          </div>
        </div>
      )}
      <p className="tiny muted" style={{ marginTop: 6 }}>
        Auto-tracked trackers pull their data from another record type in your PDS; manual logging is turned off while connected.
      </p>
    </div>
  )
}

// Editable icon + name + description — the create sheet sets them, this keeps them
// editable afterwards (dirty → Save). The emoji tile sits inline with the name so
// the icon and name share one compact row; tapping the tile opens the picker and
// the change saves immediately (name/description commit via the dirty Save button).
function DetailsSettings({ tracker, substrate }) {
  const v = tracker.value || {}
  const [name, setName] = useState(v.name || '')
  const [desc, setDesc] = useState(v.description || '')
  const [dirty, setDirty] = useState(false)
  useEffect(() => {
    setName(tracker.value?.name || '')
    setDesc(tracker.value?.description || '')
    setDirty(false)
  }, [tracker.uri])
  const save = () => {
    if (!name.trim()) return
    updateTracker(tracker, { name: name.trim(), description: desc.trim() || undefined })
    setDirty(false)
    pushToast('Details saved', 'success')
  }
  const touch = (fn) => (val) => {
    fn(val)
    setDirty(true)
  }
  return (
    <>
      <div className="field">
        <label>Name</label>
        <div className="icon-name-row">
          <EmojiPicker
            value={v.icon || ''}
            onChange={(val) => updateTracker(tracker, { icon: val || undefined })}
            kind={substrate}
            variant="glyph"
          />
          <input className="input grow" value={name} onChange={(e) => touch(setName)(e.target.value)} maxLength={100} aria-label="Name" />
        </div>
      </div>
      <div className="field">
        <label>Description</label>
        <textarea
          className="textarea"
          rows={2}
          value={desc}
          onChange={(e) => touch(setDesc)(e.target.value)}
          placeholder="What is this tracking, and why?"
          maxLength={1000}
        />
        {dirty && (
          <button className="btn btn-primary" onClick={save} disabled={!name.trim()} style={{ marginTop: 8 }}>
            Save details
          </button>
        )}
      </div>
    </>
  )
}

export function TrackerSettings({ tracker, onClose, confirm, setConfirm }) {
  const { folders, preferences, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const substrate = substrateOf(tracker)
  const connectable = isConnectable(tracker)
  const entryCount = (entriesByTracker[tracker.uri] || []).length
  const qlMode = quickLogModeFor(normalizeQuickLog(preferences?.value?.quickLog), tracker.uri)
  const noPresets = substrate === 'number' && !(v.presets && v.presets.length)
  const doCopy = async () => {
    const t = await copyTracker(substrate, v)
    pushToast('Copied to a new tracker', 'success')
    onClose()
    openDetail(t.uri)
  }
  const doExport = (format) => {
    const list = entriesByTracker[tracker.uri] || []
    if (format === 'csv') exportTrackerCsv(tracker, list)
    else exportTrackerJson(tracker, list)
    pushToast('Export downloaded', 'success')
  }
  return (
    <div className="stack rule-top" style={{ gap: 10, paddingTop: 14 }}>
      <div className="small strong secondary">Settings</div>
      <DetailsSettings tracker={tracker} substrate={substrate} />
      <GoalSettings tracker={tracker} />
      {substrate !== 'project' && (
        <div className="field">
          <label>Quick Log</label>
          <Segmented
            value={qlMode}
            onChange={(val) => setQuickLogMode(tracker.uri, val)}
            options={[
              { value: 'off', label: 'Off' },
              { value: 'full', label: 'Full' },
              { value: 'square', label: 'Square' },
            ]}
          />
          <p className="tiny muted">
            Whether this tracker appears in the Quick Log sheet. <strong>Full</strong> shows status and inputs; <strong>Square</strong> is a
            one-tap button.
            {qlMode === 'square' && noPresets ? ' Add a quick-log preset below so a square button can log an amount in one tap.' : ''}{' '}
            Reorder and group buttons from the Quick Log sheet’s Customize menu.
          </p>
        </div>
      )}
      {substrate === 'number' && !hasConnection(tracker) && <NumberConfigSettings tracker={tracker} />}
      {substrate === 'list' && <ListConfigSettings tracker={tracker} />}
      {substrate === 'dataset' && <StructuredSchemaSettings tracker={tracker} />}
      {connectable && <ConnectionSettings tracker={tracker} />}
      <EngagementSettings tracker={tracker} />
      <ShareSettings tracker={tracker} />
      <div className="field">
        <label>Folders</label>
        <div className="row wrap" style={{ gap: 8 }}>
          {folders.map((f) => {
            const on = (f.value?.members || []).includes(tracker.uri)
            return (
              <button
                key={f.uri}
                className={`chip${on ? ' chip-active' : ''}`}
                onClick={() => toggleFolderMember(f, tracker.uri)}
              >
                <span className="chip-glyph">
                  <TrackerGlyph icon={f.value?.icon} substrate="project" size={13} />
                </span>
                <span>{f.value?.name || 'Folder'}</span>
                {on && <Check size={12} strokeWidth={3} />}
              </button>
            )
          })}
          <button className="chip chip-ghost" onClick={() => openFolder(null)}>
            <FolderPlus size={13} /> New
          </button>
        </div>
      </div>
      <div className="field">
        <label>Visibility</label>
        <Segmented
          value={v.visibility === 'public' ? 'public' : 'unlisted'}
          onChange={(val) => setVisibility(tracker, val)}
          options={[
            { value: 'unlisted', label: 'Unlisted' },
            { value: 'public', label: 'Public' },
          ]}
        />
        <p className="tiny muted">
          Public trackers can appear in social features. Every AT Protocol record is world-readable either way; “unlisted” is not privacy.
        </p>
      </div>
      {entryCount > 0 && (
        <div className="field">
          <label>Export</label>
          <div className="row wrap" style={{ gap: 8 }}>
            <button className="chip chip-ghost" onClick={() => doExport('csv')}>
              <Download size={13} /> CSV
            </button>
            <button className="chip chip-ghost" onClick={() => doExport('json')}>
              <Download size={13} /> JSON
            </button>
          </div>
          <p className="tiny muted" style={{ marginTop: 4 }}>
            Download this tracker’s {entryCount} logged {entryCount === 1 ? 'entry' : 'entries'}. Your data already lives in
            your own PDS — this is just a local copy.
          </p>
        </div>
      )}
      <div className="row wrap" style={{ gap: 8 }}>
        <button className="btn" onClick={() => toggleArchive(tracker)}>
          <Archive size={16} /> {archived ? 'Unarchive' : 'Archive'}
        </button>
        <button className="btn" onClick={doCopy}>
          <Copy size={16} /> Duplicate
        </button>
        {!confirm ? (
          <button className="btn danger-text" style={{ marginLeft: 'auto' }} onClick={() => setConfirm(true)}>
            <Trash2 size={16} /> Delete
          </button>
        ) : (
          <button
            className="btn btn-danger"
            style={{ marginLeft: 'auto' }}
            onClick={async () => {
              await deleteTracker(tracker)
              onClose()
            }}
          >
            Delete{entryCount > 0 ? ` + ${entryCount} ${entryCount === 1 ? 'log' : 'logs'}` : ''}
          </button>
        )}
      </div>
    </div>
  )
}
