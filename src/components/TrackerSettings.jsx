import { useState, useEffect, useMemo } from 'react'
import {
  Plus,
  Trash2,
  Archive,
  ArchiveRestore,
  FolderPlus,
  Copy,
  Zap,
  Pencil,
  Download,
  ArrowLeft,
  Trophy,
  History,
} from 'lucide-react'
import Sheet from './Sheet.jsx'
import Segmented from './Segmented.jsx'
import EmojiPicker from './EmojiPicker.jsx'
import GoalSettings from './GoalSettings.jsx'
import NumberConfigSettings from './NumberConfigSettings.jsx'
import ListConfigSettings from './ListConfigSettings.jsx'
import StructuredSchemaSettings from './StructuredSchemaSettings.jsx'
import TimeConfigSettings from './TimeConfigSettings.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import ListDetail from './ListDetail.jsx'
import StructuredDetail from './StructuredDetail.jsx'
import TimeDetail from './TimeDetail.jsx'
import GameDetail, { liveMatchRkey } from './GameDetail.jsx'
import ProjectDetail from './ProjectDetail.jsx'
import NumberEntryBar from './NumberEntryBar.jsx'
import ChoiceBar from './ChoiceBar.jsx'
import ClockBar from './ClockBar.jsx'
import ShareSettings from './ShareSettings.jsx'
import EngagementSettings from './EngagementSettings.jsx'
import { GoalStatus, StatRows, dayStates, barsFor, hasReading, emptyDayValue, RANGE_LABEL, axisEnds } from './NumberDetail.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Section from './grain/Section.jsx'
import Glyph from './grain/Glyph.jsx'
import Banner from './grain/Banner.jsx'
import Bars from './grain/Bars.jsx'
import DayDots from './grain/DayDots.jsx'
import SpecList from './grain/SpecList.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { TextField } from './grain/Field.jsx'
import {
  SUBSTRATE_META,
  INPUT_METHOD_META,
  substrateOf,
  inputMethodOf,
  isConnectable,
} from '../constants/kinds.js'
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
  backfillWithFeedback,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { withinRange } from '../utils/analytics.js'
import {
  habitStreak,
  habitPeriod,
  habitTarget,
  successCount,
  meanScaled,
  allTimeMaxScaled,
  valuesByDate,
  PERIOD_LABEL,
} from '../utils/metrics.js'
import { fromStored } from '../utils/scale.js'
import { formatNum, formatReading } from '../utils/format.js'
import {
  openFolder,
  openDetail,
  openHistory,
  openLogComposer,
  openFormComposer,
  openScorecard,
} from '../state/uiStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { useWakeLock } from '../hooks/useWakeLock.js'
import SheetScreenControls from './SheetScreenControls.jsx'
import { pushToast } from '../state/toastStore.js'

// Extracted from TrackerDetailSheet.jsx so the solo view and the settings screen
// can be rebuilt independently. Behaviour unchanged.

const round2 = (n) => Math.round(n * 100) / 100

const RANGE_DAYS = { week: 7, month: 30, year: 365 }
const RANGE_OPTIONS = [
  { value: 'week', label: 'Week', short: '7d' },
  { value: 'month', label: 'Month', short: '30d' },
  { value: 'year', label: 'Year', short: '1y' },
]


// The one dim sentence under the tracker's name. THREE CLAUSES, hard cap: at
// .64rem in a head that also holds a glyph and three buttons, Practice's five
// ("Time · Timer · 3 categories · 6h 25m / 1h · streak 14") had nowhere to go
// but the ellipsis. What survives is what the tracker IS — the live reading
// already speaks in the body, in the accent, the moment the sheet opens.
const HEAD_CLAUSES = 3

export function configLine(tracker, entries, substrate, method) {
  const config = []
  const status = []
  const meta = SUBSTRATE_META[substrate]
  if (meta) config.push(meta.label)
  const mm = method ? INPUT_METHOD_META[method] : null
  // Dataset's substrate and its one input method are both called "Multi-field";
  // printing both rendered "Multi-field · Multi-field" with a separator between
  // a word and itself.
  if (mm && mm.label !== meta?.label) config.push(mm.label)
  if (substrate === 'project') {
    // Project keeps its count here: its body deliberately prints only the
    // derived percentage, so the head is the one place "2 of 4 done" reads.
    const ms = tracker.value?.milestones || []
    if (ms.length) {
      const done = projectMilestoneStatus(tracker).filter((r) => r.done).length
      status.push(`${done} of ${ms.length} done`)
    }
    return { config, status }
  }
  // No goal or streak clause here. Every substrate body opens with GoalStatus
  // and a streak stat row, so a status clause in the head repeated the first
  // body rows verbatim on arrival — "1,400 / 2,000 ml · streak 2" 60px above
  // "Goal 1,400 / 2,000 ml" over "day streak 2". The note keeps configuration
  // (substrate · input · unit / category count).
  const v = tracker.value || {}
  if (v.unit) config.push(v.unit)
  else if ((v.categories || []).length) {
    const n = v.categories.length
    config.push(`${n} ${n === 1 ? 'category' : 'categories'}`)
  }
  return { config: config.slice(0, HEAD_CLAUSES), status }
}

// SPEC TEXT — the tracker's whole configuration as readable lines (rule 5).
export function specItems(tracker, entries) {
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const method = inputMethodOf(tracker)
  const goal = v.goal
  const items = [
    { key: 'name', label: 'name', value: v.name || '—' },
    { key: 'substrate', label: 'substrate', value: SUBSTRATE_META[substrate]?.label || substrate || '—' },
  ]
  if (method) items.push({ key: 'input', label: 'input', value: INPUT_METHOD_META[method]?.label || method })
  if (v.unit) items.push({ key: 'unit', label: 'unit', value: v.unit })
  if (substrate === 'number') items.push({ key: 'scale', label: 'scale', value: String(v.scale || 0) })
  if (v.rating) items.push({ key: 'rating', label: 'rating', value: `${v.rating.min}–${v.rating.max}` })
  if (v.entry && (v.entry.min != null || v.entry.max != null || v.entry.step != null)) {
    items.push({
      key: 'bounds',
      label: 'bounds',
      value: [v.entry.min != null ? `min ${v.entry.min}` : null, v.entry.max != null ? `max ${v.entry.max}` : null, v.entry.step != null ? `step ${v.entry.step}` : null]
        .filter(Boolean)
        .join(' · '),
    })
  }
  items.push({
    key: 'goal',
    label: 'goal',
    value: goal?.type
      ? [goal.type, goal.aggregation, goal.targetValue != null ? `target ${goal.targetValue}` : null, goal.cadence?.frequency]
          .filter(Boolean)
          .join(' · ')
      : 'none (open)',
  })
  if ((v.categories || []).length) items.push({ key: 'categories', label: 'categories', value: v.categories.join(', ') })
  if ((v.vocabulary || []).length) items.push({ key: 'vocabulary', label: 'vocabulary', value: v.vocabulary.join(', ') })
  if ((v.fields || []).length)
    items.push({ key: 'fields', label: 'fields', value: v.fields.map((f) => f.label || f.key).join(', ') })
  if ((v.rollups || []).length)
    items.push({ key: 'rollups', label: 'rollups', value: v.rollups.map((r) => `${r.label || r.key} = ${r.expr}`).join(' · ') })
  if ((v.milestones || []).length) items.push({ key: 'milestones', label: 'milestones', value: String(v.milestones.length) })
  if (hasConnection(tracker))
    items.push({
      key: 'connection',
      label: 'connection',
      value: `${v.connection.collection} · ${v.connection.metric || 'count'}${v.connection.field ? ` · ${v.connection.field}` : ''}`,
    })
  items.push({ key: 'visibility', label: 'visibility', value: v.visibility === 'public' ? 'public' : 'unlisted' })
  if (v.engagement) items.push({ key: 'engagement', label: 'engagement', value: v.engagement })
  if (v.share?.enabled)
    items.push({ key: 'share', label: 'auto-share', value: `${v.share.trigger || 'cadence'}${v.share.every ? ` · every ${v.share.every}` : ''}` })
  items.push({ key: 'entries', label: 'entries', value: String(entries.length) })
  if (v.createdAt) items.push({ key: 'created', label: 'created', value: v.createdAt.slice(0, 10) })
  if (v.archivedAt) items.push({ key: 'archived', label: 'archived', value: v.archivedAt.slice(0, 10) })
  items.push({ key: 'uri', label: 'at-uri', value: tracker.uri })
  return items
}

// Connect / edit / disconnect an auto-tracking source for a Number tracker.
function ConnectionSettings({ tracker }) {
  const connected = hasConnection(tracker)
  const scale = tracker.value?.scale || 0
  const conn = tracker.value?.connection
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState(null)
  const [importPast, setImportPast] = useState(false)
  const [saving, setSaving] = useState(false)
  const [backfilling, setBackfilling] = useState(false)
  useEffect(() => {
    setEditing(false)
    setDraft(null)
    setImportPast(false)
  }, [tracker.uri])

  const save = async () => {
    const c = cleanConnection(draft)
    if (!c) {
      pushToast('Pick a collection to connect.')
      return
    }
    const alsoImport = importPast
    setSaving(true)
    try {
      await connectTracker(tracker, c)
      setEditing(false)
      setImportPast(false)
      pushToast(alsoImport ? 'Connected. Importing history…' : 'Connected. Auto-tracking on.', 'success')
    } finally {
      setSaving(false)
    }
    // Save first, import second: the backfill reads the connection we just
    // wrote, so a changed collection/metric imports under the new config.
    if (alsoImport) {
      setBackfilling(true)
      try {
        await backfillWithFeedback(tracker)
      } finally {
        setBackfilling(false)
      }
    }
  }
  const remove = async () => {
    await disconnectTracker(tracker)
    setEditing(false)
    pushToast('Disconnected. Your logged data stays.', 'success')
  }
  const backfill = async () => {
    setBackfilling(true)
    try {
      await backfillWithFeedback(tracker)
    } finally {
      setBackfilling(false)
    }
  }

  return (
    <Section label="Auto-tracking">
      {connected && !editing && (
        <>
          <Group>
            <Row units={1} label="Collection" value={conn.collection} />
            <Row units={1} label="Metric" value={conn.metric || 'count'} tone="quiet" />
          </Group>
          <div className="g-inline g-mt-3">
            <Btn
              size="sm"
              onClick={() => {
                setDraft({ ...conn })
                setEditing(true)
              }}
            >
              Edit
            </Btn>
            <Btn size="sm" onClick={backfill} disabled={backfilling}>
              {backfilling ? 'Importing…' : conn.backfilledAt ? 'Import history again' : 'Backfill now'}
            </Btn>
            <Btn size="sm" variant="danger" onClick={remove}>
              Disconnect
            </Btn>
          </div>
          <p className="g-lede g-mt-3">
            New days sync automatically when you open the app. <b>Backfill now</b> is a one-off import of your past{' '}
            {conn.collection.split('.').pop()} records from before you connected; it runs in the background and is
            flagged so it can be kept out of feeds.
            {conn.backfilledAt ? ' Imported once already — running it again picks up anything missed.' : ''}
          </p>
        </>
      )}
      {!connected && !editing && (
        <Chip
          ghost
          icon={<Zap size={13} />}
          onClick={() => {
            setDraft({ metric: 'count', dateField: 'createdAt' })
            setEditing(true)
          }}
        >
          Connect a lexicon
        </Chip>
      )}
      {editing && (
        <div className="g-stack">
          <ConnectionForm
            value={draft}
            onChange={setDraft}
            scale={scale}
            backfill={importPast}
            onBackfillChange={setImportPast}
          />
          <div className="g-inline">
            <Btn
              className="g-grow"
              onClick={() => {
                setEditing(false)
                setImportPast(false)
              }}
              disabled={saving}
            >
              Cancel
            </Btn>
            {/* The label carries the whole action: with the toggle on, Connect
                also runs the import, and saying so is cheaper than a surprise. */}
            <Btn variant="primary" className="g-grow" onClick={save} disabled={saving || !draft?.collection}>
              {saving ? 'Connecting…' : importPast ? 'Connect & import' : 'Connect'}
            </Btn>
          </div>
        </div>
      )}
      <p className="g-lede g-mt-3">
        Auto-tracked trackers pull their data from another record type in your PDS; manual logging is turned off while
        connected.
      </p>
    </Section>
  )
}

// Editable icon + name + description — the create sheet sets them, this keeps
// them editable afterwards (dirty → Save). Tapping the emoji tile opens the
// picker and the change saves immediately.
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
  return (
    <Section label="Details">
      <div className="g-stack">
        <div className="g-inline">
          <EmojiPicker
            value={v.icon || ''}
            onChange={(val) => updateTracker(tracker, { icon: val || undefined })}
            kind={substrate}
            variant="glyph"
            suggestFrom={`${name} ${desc}`}
          />
          <input
            className="g-input g-grow"
            value={name}
            onChange={(e) => {
              setName(e.target.value)
              setDirty(true)
            }}
            maxLength={100}
            aria-label="Name"
            placeholder="Name"
          />
        </div>
        <TextField
          label="Description"
          value={desc}
          onChange={(next) => {
            setDesc(next)
            setDirty(true)
          }}
          multiline
          rows={3}
          maxLength={1000}
          placeholder="What is this tracking, and why?"
        />
        {dirty && (
          <Btn variant="primary" onClick={save} disabled={!name.trim()}>
            Save details
          </Btn>
        )}
      </div>
    </Section>
  )
}

export function TrackerSettings({ tracker, entries, onClose, confirm, setConfirm }) {
  const { folders, preferences, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const substrate = substrateOf(tracker)
  const connectable = isConnectable(tracker)
  const list = entriesByTracker[tracker.uri] || entries || []
  const entryCount = list.length
  const qlMode = quickLogModeFor(normalizeQuickLog(preferences?.value?.quickLog), tracker.uri)
  const noPresets = substrate === 'number' && !(v.presets && v.presets.length)
  const doCopy = async () => {
    const t = await copyTracker(substrate, v)
    pushToast('Copied to a new tracker', 'success')
    onClose()
    openDetail(t.uri)
  }
  const doExport = (format) => {
    if (format === 'csv') exportTrackerCsv(tracker, list)
    else exportTrackerJson(tracker, list)
    pushToast('Export downloaded', 'success')
  }
  return (
    <div className="g-stack">
      {/* Rule 5: nothing about a tracker is gated — the spec opens the screen. */}
      <Section label="Spec">
        <SpecList items={specItems(tracker, list)} onCopy={() => pushToast('Spec copied', 'success')} />
      </Section>

      <DetailsSettings tracker={tracker} substrate={substrate} />
      <GoalSettings tracker={tracker} />

      {substrate !== 'project' && (
        <Section label="Quick Log">
          <Segmented
            value={qlMode}
            onChange={(val) => setQuickLogMode(tracker.uri, val)}
            block
            ariaLabel="Quick Log mode"
            options={[
              { value: 'off', label: 'Off' },
              { value: 'full', label: 'Full' },
              { value: 'square', label: 'Square' },
            ]}
          />
          <p className="g-lede g-mt-3">
            Whether this tracker appears in the Quick Log sheet. <b>Full</b> shows status and inputs; <b>Square</b> is a
            one-tap button.
            {qlMode === 'square' && noPresets
              ? ' Add a quick-log preset below so a square button can log an amount in one tap.'
              : ''}{' '}
            Reorder and group buttons from the Quick Log sheet’s Customize menu.
          </p>
        </Section>
      )}

      {substrate === 'number' && !hasConnection(tracker) && <NumberConfigSettings tracker={tracker} />}
      {substrate === 'time' && <TimeConfigSettings tracker={tracker} />}
      {substrate === 'list' && <ListConfigSettings tracker={tracker} />}
      {substrate === 'dataset' && <StructuredSchemaSettings tracker={tracker} />}
      {connectable && <ConnectionSettings tracker={tracker} />}
      <EngagementSettings tracker={tracker} />
      <ShareSettings tracker={tracker} />

      <Section label="Folders">
        <ChipStrip>
          {folders.map((f) => {
            const on = (f.value?.members || []).includes(tracker.uri)
            return (
              <Chip key={f.uri} selected={on} onClick={() => toggleFolderMember(f, tracker.uri)}>
                {f.value?.name || 'Folder'}
              </Chip>
            )
          })}
          <Chip ghost icon={<FolderPlus size={13} />} onClick={() => openFolder(null)}>
            New
          </Chip>
        </ChipStrip>
      </Section>

      <Section label="Visibility">
        <Segmented
          value={v.visibility === 'public' ? 'public' : 'unlisted'}
          onChange={(val) => setVisibility(tracker, val)}
          block
          ariaLabel="Visibility"
          options={[
            { value: 'unlisted', label: 'Unlisted' },
            { value: 'public', label: 'Public' },
          ]}
        />
        <p className="g-lede g-mt-3">
          Public trackers can appear in social features. Every AT Protocol record is world-readable either way;
          “unlisted” is not privacy.
        </p>
      </Section>

      {entryCount > 0 && (
        <Section label="Export">
          <div className="g-inline">
            <Btn size="sm" icon={<Download size={14} />} onClick={() => doExport('csv')}>
              CSV
            </Btn>
            <Btn size="sm" icon={<Download size={14} />} onClick={() => doExport('json')}>
              JSON
            </Btn>
          </div>
          <p className="g-lede g-mt-3">
            Download this tracker’s {entryCount} logged {entryCount === 1 ? 'entry' : 'entries'}. Your data already lives
            in your own PDS — this is just a local copy.
          </p>
        </Section>
      )}

      <Section label="Manage">
        <Group>
          <Row
            units={2}
            label={archived ? 'Unarchive' : 'Archive'}
            sub={archived ? 'Bring it back and log again' : 'Retire it without deleting anything'}
            icon={archived ? <ArchiveRestore size={16} /> : <Archive size={16} />}
            onPress={() => toggleArchive(tracker)}
          />
          <Row
            units={2}
            label="Duplicate"
            sub="A fresh tracker with the same configuration"
            icon={<Copy size={16} />}
            onPress={doCopy}
          />
        </Group>
        {!confirm ? (
          <Btn variant="quiet" block className="g-mt-3" icon={<Trash2 size={16} />} onClick={() => setConfirm(true)}>
            Delete tracker
          </Btn>
        ) : (
          <Btn
            variant="danger"
            block
            className="g-mt-3"
            icon={<Trash2 size={16} />}
            onClick={async () => {
              await deleteTracker(tracker)
              onClose()
            }}
          >
            Delete{entryCount > 0 ? ` + ${entryCount} ${entryCount === 1 ? 'log' : 'logs'}` : ''}
          </Btn>
        )}
      </Section>
    </div>
  )
}


export default TrackerSettings
