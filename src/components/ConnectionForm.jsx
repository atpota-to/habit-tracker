import { useState } from 'react'
import { Zap } from 'lucide-react'
import LexiconPicker from './LexiconPicker.jsx'
import ConnectionFilters from './ConnectionFilters.jsx'
import Btn from './grain/Btn.jsx'
import Row, { Group } from './grain/Row.jsx'
import Field, { TextField } from './grain/Field.jsx'
import OptionList from './grain/OptionList.jsx'
import Label from './grain/Label.jsx'
import Banner from './grain/Banner.jsx'
import Toggle from './grain/Toggle.jsx'
import { previewConnection } from '../state/trackerStore.js'
import { summarizeEntries, localDateOf } from '../utils/connection.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

// Each metric's consequence in ONE line: a `.g-sub` is a single line inside a 2u
// row, so a two-clause sentence here was always cut mid-word ("Pair with …").
// The clause the sentences shared moved to the hint under the group.
const METRICS = [
  { value: 'count', label: 'Records', sub: 'One point per record — posts per day' },
  { value: 'distinct', label: 'Unique', sub: 'New values of the field below, counted once each' },
  { value: 'sum', label: 'Sum field', sub: 'Adds up the number field below, per day' },
]

// Controlled editor for a tracker.connection object. `value` may be null.
// Connections are Number-only (R7): the CALLER gates rendering on
// `isConnectable(tracker)` — this form assumes it's only mounted for numbers.
//
// A connection only ever imports days from `connectedAt` forward, so the two
// questions the form has to answer are "what will this read?" (Preview) and
// "what about everything before now?" (the import toggle). Pass
// `onBackfillChange` to offer the second one — the CALLER runs the backfill,
// because at create time the tracker doesn't exist yet: the create sheet fires
// it the moment the record lands, the settings editor fires it on Save.
//
// GRAIN: nothing behind an "Advanced" fold. The date field and the conditions —
// the two things that used to be hidden — are rows like everything else.
export default function ConnectionForm({ value, onChange, scale = 0, backfill = false, onBackfillChange }) {
  const conn = value || {}
  const [preview, setPreview] = useState(null)
  const [previewing, setPreviewing] = useState(false)
  const [previewErr, setPreviewErr] = useState('')

  // A preview describes the config that produced it — once anything above
  // changes, its numbers (and the "older days" count under the toggle) are a
  // lie, so drop them rather than let them go stale on screen.
  const patch = (p) => {
    setPreview(null)
    onChange({ ...conn, ...p })
  }
  const metric = conn.metric || 'count'
  const needsField = metric === 'distinct' || metric === 'sum'
  // An already-connected tracker measures "past" from connectedAt (the forward
  // sync owns everything after it); a new one measures it from today. This is
  // the same boundary syncConnectedTracker tags entries `backfill:true` at.
  const connected = !!conn.connectedAt
  const windowStart = localDateOf(conn.connectedAt) || localDateOf(new Date().toISOString())

  const runPreview = async () => {
    if (!conn.collection) return
    setPreviewing(true)
    setPreviewErr('')
    setPreview(null)
    try {
      const res = await previewConnection(conn, scale)
      if (!res) {
        setPreviewErr('Sign in to preview.')
        return
      }
      const sum = summarizeEntries(res.entries, conn.metric || 'count')
      // Preview reads the WHOLE collection, but only days from windowStart
      // forward are materialized without an import — so count the rest and say so.
      const past = res.entries.filter((e) => (e.value?.date || '') < windowStart).length
      setPreview({ ...res, days: sum.days, total: fromStored(sum.total, scale), past })
    } catch (e) {
      setPreviewErr('Could not read that collection.')
    } finally {
      setPreviewing(false)
    }
  }

  // One line, because `.g-sub` is one line inside a 2u row.
  const backfillSub = !preview
    ? connected
      ? 'Imports records from before you connected'
      : 'Imports records from before today'
    : !preview.past
      ? 'Nothing older to import'
      : backfill
        ? `${formatNum(preview.past)} older days come in`
        : `${formatNum(preview.past)} older days stay out`

  return (
    <div className="g-stack">
      <LexiconPicker value={conn.collection || ''} onChange={(c) => patch({ collection: c })} />
      <p className="g-lede">
        Pick a record type from your repo. Its records are read from your PDS and counted by day.
      </p>

      {/* The three choices are on screen — a summary row that unfolded them hid
          two thirds of the decision behind a tap with no affordance, and rule 5
          says nothing is gated. */}
      <Field label="Count as" hint="Records or Unique paired with a Sum goal gives you a running total.">
        <OptionList ariaLabel="Count as" value={metric} onChange={(m) => patch({ metric: m })} options={METRICS} />
      </Field>

      {needsField && (
        <TextField
          label={metric === 'distinct' ? 'Unique field' : 'Number field'}
          value={conn.field || ''}
          onChange={(val) => patch({ field: val.trim() })}
          placeholder={metric === 'distinct' ? 'artistName' : 'durationMs'}
          hint="Dot-path into each record (e.g. artistName, subject.uri)."
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
        />
      )}

      <TextField
        label="Date field"
        value={conn.dateField || ''}
        onChange={(val) => patch({ dateField: val.trim() })}
        placeholder="createdAt"
        hint="Which timestamp buckets records into days (default createdAt)."
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
      />

      <Field
        label="Only count records where…"
        hint="Every condition must pass for a record to count — e.g. embed.$type is app.bsky.embed.external."
      >
        <ConnectionFilters collection={conn.collection} filters={conn.filters || []} onChange={(filters) => patch({ filters })} />
      </Field>

      {onBackfillChange && (
        <Field label="History" hint="Imported days are flagged, so they stay out of the feed.">
          <Group>
            <Toggle
              label="Import past history"
              sub={backfillSub}
              checked={!!backfill}
              onChange={onBackfillChange}
              onLabel="Import"
              offLabel={connected ? 'From now' : 'From today'}
            />
          </Group>
        </Field>
      )}

      <div className="g-stack">
        <Btn icon={<Zap size={15} />} onClick={runPreview} disabled={!conn.collection || previewing}>
          {previewing ? 'Reading…' : 'Preview'}
        </Btn>
        {preview && (
          <>
            <Label>What we read</Label>
            <Group>
              <Row units={1} label="Records" value={formatNum(preview.records)} tone="accent" />
              <Row units={1} label="Days" value={formatNum(preview.days)} tone="accent" />
              <Row units={1} label="Total" value={formatNum(Math.round(preview.total * 100) / 100)} tone="accent" />
              {/* What Preview reads is not what a connection keeps: everything
                  older than the window only lands if the import above is on. */}
              {preview.past > 0 && (
                <Row
                  units={1}
                  label={connected ? 'Before you connected' : 'Before today'}
                  value={`${formatNum(preview.past)} days${backfill ? '' : ' — not imported'}`}
                  tone={backfill ? 'accent' : 'quiet'}
                />
              )}
              {preview.capped && <Row units={1} label="Sample" value="Capped — older records not read" tone="quiet" />}
            </Group>
          </>
        )}
        {previewErr && <Banner tone="err">{previewErr}</Banner>}
      </div>
    </div>
  )
}
