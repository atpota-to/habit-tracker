import { useCallback, useEffect, useMemo, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sheet from './mt/Sheet.jsx'
import Words from './mt/Words.jsx'
import Swatches from './mt/Swatches.jsx'
import Sw from './mt/Sw.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import { specItems as mtSpecItems, serializeSpec } from './mt/spec.js'
import EmojiPicker from './EmojiPicker.jsx'
import useEscapeClose from './settings/useEscapeClose.js'
import GoalSettings from './GoalSettings.jsx'
import ShareSettings from './ShareSettings.jsx'
import EngagementSettings from './EngagementSettings.jsx'
import NumberConfigSettings from './NumberConfigSettings.jsx'
import ListConfigSettings from './ListConfigSettings.jsx'
import StructuredSchemaSettings from './StructuredSchemaSettings.jsx'
import TimeConfigSettings from './TimeConfigSettings.jsx'
import ConnectionForm from './ConnectionForm.jsx'
import {
  SUBSTRATE_META,
  INPUT_METHOD_META,
  substrateOf,
  inputMethodOf,
  isConnectable,
} from '../constants/kinds.js'
import {
  useTrackers,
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
  spaceOf,
} from '../state/trackerStore.js'
import { exportTrackerCsv, exportTrackerJson } from '../utils/exportData.js'
import { normalizeQuickLog, modeFor as quickLogModeFor } from '../utils/quicklog.js'
import { hasConnection, cleanConnection } from '../utils/connection.js'
import { labelOf } from '../utils/labels.js'
import { sameRepo } from '../utils/spaceUri.js'
import { settingsSummary, lockNote, plural } from '../utils/trackSettingsView.js'
import { openFolder, openDetail } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'

/**
 * TRACK SETTINGS — every option a track has, as rows (Settings.dc.html).
 *
 * Rule 5: nothing here is gated by usage or hidden behind a menu. Two things
 * lock once entries exist — the step a measure snaps to and a rating's bounds
 * — and a locked row prints the word LOCKED and the reason rather than
 * disappearing. Only the destructive and rare actions sit at the bottom under
 * "More".
 *
 * It renders as a PAGE (`RecordEdit`, `/…/edit`) and as the second view of the
 * solo sheet (`TrackerDetailSheet`); the host owns the top bar either way, so
 * this is the head block, the sections and the closing foot.
 *
 * Props unchanged: `{ tracker, entries, onClose, confirm, setConfirm }` — the
 * two-step delete is the host's state, so the confirm survives a re-render.
 */

const HEAD_CLAUSES = 3

/**
 * The clauses the SOLO head prints under a track's name — what the track IS,
 * never its status (the body already speaks that). Kept here because the
 * settings summary names the same things.
 */
export function configLine(tracker, entries, substrate, method) {
  const config = []
  const status = []
  const meta = SUBSTRATE_META[substrate]
  if (meta) config.push(meta.label)
  const mm = method ? INPUT_METHOD_META[method] : null
  // A substrate whose one input method carries the same word would print a
  // separator between a word and itself.
  if (mm && mm.label !== meta?.label) config.push(mm.label)
  if (substrate === 'project') {
    const ms = tracker.value?.milestones || []
    if (ms.length) {
      const done = projectMilestoneStatus(tracker).filter((r) => r.done).length
      status.push(`${done} of ${ms.length} done`)
    }
    return { config, status }
  }
  const v = tracker.value || {}
  if (v.unit) config.push(v.unit)
  else if ((v.categories || []).length) config.push(plural(v.categories.length, 'category', 'categories'))
  return { config: config.slice(0, HEAD_CLAUSES), status }
}

/**
 * The track's whole configuration as `key: value` lines.
 *
 * ONE grammar: `mt/spec.js` writes what it can read back, so a spec copied
 * here pastes into the wizard and rebuilds the same track.
 */
export function specItems(tracker) {
  return mtSpecItems(tracker, substrateOf(tracker))
}

// ---------------------------------------------------------------- connection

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
      pushToast(alsoImport ? 'Connected. Importing history…' : 'Connected. Auto-tracking on.')
    } finally {
      setSaving(false)
    }
    // Save first, import second: the import reads the connection just written,
    // so a changed collection imports under the new config.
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
    pushToast('Disconnected. Everything already logged stays.')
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
    <Section label="Connection" note="auto-tracking, number only">
      {connected && !editing ? (
        <>
          <Group>
            <Row k="Source" v={conn.collection} />
            <Row k="Counts" v={conn.metric || 'count'} />
            {conn.field ? <Row k="Field" v={conn.field} /> : null}
            <Row k="Connected" v={String(conn.connectedAt || '').slice(0, 10)} />
            <Row
              k="History"
              v={conn.backfilledAt ? `Imported ${String(conn.backfilledAt).slice(0, 10)}` : 'Not imported'}
              note="New days sync when you open the app. Importing reads everything from before you connected; it runs in the background and is flagged so it stays out of the feed."
            />
          </Group>
          <div className="mt-flex mt-gap-2 mt-mt-3">
            <Btn
              variant="line"
              size="s"
              onClick={() => {
                setDraft({ ...conn })
                setEditing(true)
              }}
            >
              Edit the connection
            </Btn>
            <Btn variant="line" size="s" onClick={backfill} disabled={backfilling}>
              {backfilling ? 'Importing…' : conn.backfilledAt ? 'Import the past again' : 'Backfill now'}
            </Btn>
            <Btn variant="text" onClick={remove}>
              Disconnect
            </Btn>
          </div>
        </>
      ) : null}

      {!connected && !editing ? (
        <>
          <Group>
            <Row
              k="Source"
              v="Not connected"
              t="›"
              ariaLabel="Connect a collection"
              onClick={() => {
                setDraft({ metric: 'count', dateField: 'createdAt' })
                setEditing(true)
              }}
              note="Pull figures from another collection in your repository — posts, plays, check-ins — instead of logging by hand."
            />
          </Group>
        </>
      ) : null}

      {editing ? (
        <>
          <ConnectionForm
            value={draft}
            onChange={setDraft}
            scale={scale}
            backfill={importPast}
            onBackfillChange={setImportPast}
          />
          <div className="mt-flex mt-gap-2 mt-mt-3">
            <Btn
              variant="line"
              onClick={() => {
                setEditing(false)
                setImportPast(false)
              }}
              disabled={saving}
            >
              Cancel
            </Btn>
            <Btn onClick={save} disabled={saving || !draft?.collection}>
              {saving ? 'Connecting…' : importPast ? 'Connect and import' : 'Connect the collection'}
            </Btn>
          </div>
        </>
      ) : null}

      {connected || editing ? (
        <p className="mt-copy mt-dim mt-mt-2">
          While a track is connected its figures come from that collection, so logging by hand is off. Disconnecting
          keeps everything already written.
        </p>
      ) : null}
    </Section>
  )
}

// ---------------------------------------------------------------- the screen

// Off or Full, and nothing between: the mark sheet always draws the track's
// own mechanic (§H), so there is no one-tap button to offer. A row that
// changes nothing is worse than no row. The stored 'square' size still reads
// as Full, so an arrangement made before this stays valid.
const QUICKLOG = [
  { id: 'off', label: 'Off' },
  { id: 'full', label: 'Full' },
]

export function TrackerSettings({ tracker, entries, onClose, confirm, setConfirm }) {
  const { folders: allFolders, preferences, entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const archived = !!v.archivedAt
  const substrate = substrateOf(tracker)
  const method = inputMethodOf(tracker)
  const connectable = isConnectable(tracker)
  const list = entriesByTracker[tracker.uri] || entries || []
  const count = list.length
  const locked = count > 0
  // A folder stores its members' at:// URIs, so it can only hold tracks from
  // its own repo: a PUBLIC folder naming a track in a space would publish that
  // space and the record inside it (utils/spaceUri.js#sameRepo, the leak rule
  // in docs/SPACES.md). A new folder is always created in the public repo, so
  // a track in a space has no "New folder" to offer either.
  const inSpace = !!spaceOf(tracker)
  const folders = useMemo(() => allFolders.filter((f) => sameRepo(f, tracker)), [allFolders, tracker])
  const qlMode = quickLogModeFor(normalizeQuickLog(preferences?.value?.quickLog), tracker.uri)

  const [name, setName] = useState(v.name || '')
  const [desc, setDesc] = useState(v.description || '')
  useEffect(() => {
    setName(tracker.value?.name || '')
    setDesc(tracker.value?.description || '')
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  const commitName = () => {
    const next = name.trim()
    if (!next || next === (v.name || '')) {
      if (!next) setName(v.name || '')
      return
    }
    updateTracker(tracker, { name: next })
  }
  const commitDesc = () => {
    const next = desc.trim()
    if (next === (v.description || '')) return
    updateTracker(tracker, { description: next || undefined })
  }

  // Escape closes the confirm, not the screen it stands on (the shared
  // backdrop only owns the sheets in the uiStore registry).
  const closeConfirm = useCallback(() => setConfirm(false), [setConfirm])
  useEscapeClose(!!confirm, closeConfirm)

  const spec = useMemo(() => specItems(tracker), [tracker])
  const copySpec = async () => {
    try {
      await navigator.clipboard.writeText(serializeSpec(tracker, substrate))
      pushToast('Spec copied')
    } catch {
      pushToast('Could not reach the clipboard', 'error')
    }
  }

  const duplicate = async () => {
    // A duplicate lands in the same repo as its original: copying a track
    // that is saved in a space must not put its name and schema on the
    // firehose (docs/SPACES.md).
    const t = await copyTracker(substrate, v, undefined, { space: spaceOf(tracker) })
    pushToast('Copied to a new track')
    onClose()
    openDetail(t.uri)
  }
  const exportAs = (format) => {
    if (format === 'csv') exportTrackerCsv(tracker, list)
    else exportTrackerJson(tracker, list)
    pushToast('Export downloaded')
  }

  const methodLabel = method ? INPUT_METHOD_META[method]?.label || method : SUBSTRATE_META[substrate]?.label || '—'

  return (
    <div className="mt-tset">
      <div className="mt-tset-head">
        <div className="mt-tset-title">
          <Sw label={tracker} size="xl" />
          <span className="mt-h mt-ellipsis">{v.name || 'Untitled track'}</span>
        </div>
        <div className="mt-tset-sub">{settingsSummary(tracker, list)}</div>
      </div>

      {/* ---- Details ---- */}
      <Section label="Details">
        <div className="mt-group mt-tset-group">
          <Field k="Name">
            <TextInput
              value={name}
              onChange={setName}
              onBlur={commitName}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  commitName()
                }
              }}
              label="Name"
              maxLength={100}
              placeholder="Name"
            />
          </Field>
          <Field k="Description">
            <TextInput
              value={desc}
              onChange={setDesc}
              onBlur={commitDesc}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  commitDesc()
                }
              }}
              label="Description"
              maxLength={1000}
              placeholder="What is this tracking, and why?"
            />
          </Field>
          <EmojiPicker
            variant="row"
            value={v.icon || ''}
            onChange={(val) => updateTracker(tracker, { icon: val || undefined })}
            substrate={substrate}
            suggestFrom={`${name} ${desc}`}
          />
          <Field
            k="Tape label"
            as="div"
            top
            note="The one colour in the app. It names the track — never its status."
          >
            <Swatches
              value={labelOf(tracker) || 'grey'}
              onChange={(id) => updateTracker(tracker, { color: id === 'grey' ? undefined : id })}
              allowNone
            />
          </Field>
        </div>

        <div className="mt-tset-sub-block">
          {folders.length ? <div className="mt-caps--s mt-mb-1">Folders</div> : null}
          <Group>
            {folders.map((f) => {
              const on = (f.value?.members || []).includes(tracker.uri)
              return (
                <Row
                  key={f.uri}
                  k={f.value?.name || 'Folder'}
                  v={on ? 'In this folder' : ''}
                  t={on ? 'Remove' : 'Add'}
                  onClick={() => toggleFolderMember(f, tracker.uri)}
                  ariaLabel={`${on ? 'Remove from' : 'Add to'} ${f.value?.name || 'folder'}`}
                />
              )
            })}
            {inSpace ? (
              folders.length ? null : (
                <Row
                  k="Folders"
                  v="None in this space"
                  lock
                  note="A folder lists its tracks by address, so it can only hold tracks from the same repo as itself. Folders are made in your public repo, and one naming this track would publish the space it is in."
                />
              )
            ) : (
              <Row
                k={folders.length ? 'New folder' : 'Folders'}
                v={folders.length ? '' : 'None yet'}
                t="›"
                onClick={() => openFolder(null)}
                ariaLabel="Make a new folder"
              />
            )}
          </Group>
        </div>
      </Section>

      {/* ---- Input ---- */}
      <Section
        label="Input"
        note={
          !locked
            ? undefined
            : substrate === 'number' || substrate === 'dataset'
              ? 'two settings lock once entries exist'
              : 'the input method locks once entries exist'
        }
      >
        <div className="mt-group mt-tset-group">
          <Row
            k="Input method"
            v={methodLabel}
            lock={locked && substrate !== 'project'}
            note={
              substrate === 'project'
                ? 'A project is a set of steps, so there is no other way to write a mark on it.'
                : locked
                  ? lockNote(count, 'Changing how a figure is read')
                  : 'How a mark is written. It locks as soon as the first entry exists.'
            }
          />

          {substrate === 'number' && !hasConnection(tracker) ? <NumberConfigSettings tracker={tracker} /> : null}
          {substrate === 'time' ? <TimeConfigSettings tracker={tracker} /> : null}
          {substrate === 'list' ? <ListConfigSettings tracker={tracker} /> : null}
          {substrate === 'dataset' ? <StructuredSchemaSettings tracker={tracker} /> : null}

          {substrate !== 'project' ? (
            <Field
              k="Quick log"
              as="div"
              top
              note="Whether this track appears in the mark sheet. It shows the track's own mechanic there — a drag, a count, the words — so there is nothing else to set."
            >
              <Words
                ariaLabel="Quick log"
                value={qlMode === 'off' ? 'off' : 'full'}
                onChange={(id) => setQuickLogMode(tracker.uri, id)}
                options={QUICKLOG}
              />
            </Field>
          ) : null}
        </div>
      </Section>

      {/* ---- Goal · Sharing · Social · Connection ---- */}
      <GoalSettings tracker={tracker} />
      <ShareSettings tracker={tracker} />
      <EngagementSettings tracker={tracker} />
      {connectable ? <ConnectionSettings tracker={tracker} /> : null}

      {/* ---- Spec ---- */}
      <Section
        label="Spec"
        note={`${plural(spec.length, 'line', 'lines')} · paste to rebuild`}
        action={
          <button type="button" className="mt-btn--text" onClick={copySpec}>
            Copy spec
          </button>
        }
      >
        <Group>
          {spec.map((i) => (
            <Row key={i.key} k={i.label} v={i.value} />
          ))}
        </Group>
      </Section>

      {/* ---- More ---- */}
      <Section label="More">
        <Group>
          <Row
            k="Duplicate"
            v="A fresh track with the same setup"
            t="›"
            onClick={duplicate}
            ariaLabel="Duplicate this track"
            note={inSpace ? 'The copy is saved in the same space as this one.' : undefined}
          />
          <Row
            k={archived ? 'Unarchive' : 'Archive'}
            v={archived ? 'Bring it back and log again' : 'Keeps the record, hides the track'}
            t="›"
            onClick={() => toggleArchive(tracker)}
          />
          <Row>
            <span className="mt-row-k">Export</span>
            <span className="mt-row-v">
              <button type="button" className="mt-btn--text" onClick={() => exportAs('csv')} disabled={!count}>
                CSV
              </button>
              <button type="button" className="mt-btn--text" onClick={() => exportAs('json')} disabled={!count}>
                JSON
              </button>
            </span>
            <span className="mt-row-t">{count ? plural(count, 'entry', 'entries') : 'nothing yet'}</span>
          </Row>
          <Row
            k="Delete"
            v={count ? `The track and its ${plural(count, 'entry', 'entries')}` : 'The track'}
            t="›"
            onClick={() => setConfirm(true)}
            ariaLabel="Delete this track"
            note="Removes the records from your repository. The AppView drops them when it sees the deletes."
          />
        </Group>

        {/* The confirm is a SHEET with the count in the button (§G "More"), so
            the irreversible tap is never one thumb-width from Export. */}
        <Sheet
          open={!!confirm}
          onClose={() => setConfirm(false)}
          title={`Delete · ${v.name || 'Track'}`}
          left={
            <button type="button" className="mt-btn--text" onClick={() => setConfirm(false)}>
              Cancel
            </button>
          }
          foot={
            <>
              <Btn variant="text" onClick={() => setConfirm(false)}>
                Keep it
              </Btn>
              <Btn
                onClick={async () => {
                  setConfirm(false)
                  await deleteTracker(tracker)
                  onClose()
                }}
              >
                Delete {v.name || 'the track'}
                {count ? ` and ${plural(count, 'entry', 'entries')}` : ''}
              </Btn>
            </>
          }
        >
          <p className="mt-copy mt-neg">
            Deleting {v.name || 'this track'} also deletes{' '}
            {count ? plural(count, 'entry', 'entries') : 'nothing else'}. This cannot be undone.
          </p>
          <p className="mt-copy mt-dim mt-mt-2">
            The records go from your repository. The AppView drops them when it sees the deletes, and anything already
            posted to Bluesky stays where it is.
          </p>
        </Sheet>
      </Section>

      <div className="mt-tset-foot">
        <span className="mt-meta mt-dim">Changes write to your repository as you make them.</span>
        <Btn onClick={onClose}>Done</Btn>
      </div>
    </div>
  )
}

export default TrackerSettings
