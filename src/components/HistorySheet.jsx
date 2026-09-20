import { useEffect, useMemo, useState } from 'react'

import Sheet from './mt/Sheet.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import Empty from './mt/Empty.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import { Log } from './mt/log/index.js'
import LogEntryActions from './LogEntryActions.jsx'

import { useTrackers, logNumber } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'

import { inputMethodOf, substrateOf } from '../constants/kinds.js'
import { hasConnection } from '../utils/connection.js'
import { formatStored, toStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'
import { dayKey, dayName, logLines, paceFor, parseDayKey } from '../utils/timeline.js'

// ─────────────────────────────────────────────────────────────────────────────
// HISTORY — the Log for ONE track (docs/multitrack.md §H).
//
// The same grammar the Log tab reads in, scoped to a single track: eight weeks
// by default, oldest at the top, today at the bottom, a day head that counts
// what was kept, and a selected line that expands with Edit · Delete. Under it,
// the path this sheet has always carried: write a figure onto a past day.
//
// Number tracks own a DAY (the deterministic per-day rkey), so a past day is
// picked and upserted with `logNumber(tracker, value, { date })`. Everything
// else appends a timestamped record, and its own composer is the only place
// that can write one — so this sheet points at it rather than pretending.
// ─────────────────────────────────────────────────────────────────────────────

const WEEK_MS = 7 * 86400000

function lastDays(n, now) {
  const out = []
  for (let i = 0; i < n; i++) {
    const d = new Date(now.getTime() - i * 86400000)
    out.push({ id: dayKey(d), label: i === 0 ? 'Today' : i === 1 ? 'Yesterday' : dayName(d) })
  }
  return out
}

function PastDay({ tracker, entries, now, onDone }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const input = inputMethodOf(tracker)
  const [date, setDate] = useState(dayKey(now))
  const [note, setNote] = useState('')
  const [value, setValue] = useState(0)
  const [saving, setSaving] = useState(false)

  const taken = (entries || []).some((e) => e.value?.date === date)
  const today = dayKey(now)

  const one = toStored(1, scale) || 1
  const target = paceFor(tracker)
  const targetStored = target != null ? toStored(target, scale) : null
  const cfg = v.entry || {}
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  let max = Number.isFinite(cfg.max) ? cfg.max : null
  if (max == null) max = Math.ceil(Math.max(targetStored || 0, todayValueScaled(entries) || 0, one * 10) * 1.5)
  if (max <= min) max = min + one
  const step = Number.isFinite(cfg.step) && cfg.step > 0 ? cfg.step : Math.max(1, Math.round((max - min) / 100))

  const save = async (next) => {
    if (saving || !date || date > today) return
    setSaving(true)
    try {
      const res = await logNumber(tracker, next ?? value, { date, note: note.trim() || undefined })
      if (res?.ok !== false) onDone()
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="mt-mb-3">
      <Field k="Day" as="div">
        <Words value={date} onChange={setDate} options={lastDays(7, now)} ariaLabel="Which day" />
      </Field>
      <Field k="Or a date">
        <TextInput type="date" value={date} onChange={setDate} max={today} label="A date" />
      </Field>
      {taken ? (
        <div className="mt-note">That day already has a figure. Saving rewrites it — a day holds one.</div>
      ) : null}

      {input === 'toggle' ? (
        <Field k="Kept" as="div">
          <Words
            value={value >= 1 ? 'yes' : 'no'}
            onChange={(id) => setValue(id === 'yes' ? 1 : 0)}
            options={[
              { id: 'yes', label: 'Yes' },
              { id: 'no', label: 'No' },
            ]}
            ariaLabel="Kept that day"
          />
        </Field>
      ) : (
        <Field k="Figure" as="div">
          <Scrub
            value={value}
            min={min}
            max={max}
            step={step}
            target={targetStored}
            unit={v.unit || undefined}
            tape={tracker}
            fine={(max - min) / step > 60}
            format={(x) => formatStored(x, scale)}
            parse={(s) => {
              const n = parseFloat(String(s).replace(/[^0-9.eE+-]/g, ''))
              return Number.isFinite(n) ? toStored(n, scale) : null
            }}
            onChange={setValue}
            ariaLabel={`The figure for ${v.name || 'this track'}`}
          />
        </Field>
      )}

      <Field k="Note">
        <TextInput value={note} onChange={setNote} placeholder="Optional" label="Note" />
      </Field>

      <div className="mt-flex mt-gap-3 mt-mt-2">
        <Btn variant="text" onClick={onDone}>
          Never mind
        </Btn>
        <Btn onClick={() => save()} disabled={saving || !date || date > today}>
          {`Write ${dayName(parseDayKey(date))}`}
        </Btn>
      </div>
    </div>
  )
}

export default function HistorySheet({ open, uri, onClose }) {
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []

  const [weeks, setWeeks] = useState(8)
  const [selected, setSelected] = useState(null)
  const [adding, setAdding] = useState(false)
  const now = useMemo(() => new Date(), [open, uri]) // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    setWeeks(8)
    setSelected(null)
    setAdding(false)
  }, [uri, open])

  const days = useMemo(() => {
    if (!tracker) return []
    return logLines([tracker], { [tracker.uri]: entries }, {
      from: dayKey(new Date(now.getTime() - weeks * WEEK_MS)),
      to: dayKey(now),
      now,
    })
  }, [tracker, entries, weeks, now])

  const readOnly = tracker ? hasConnection(tracker) : false
  const isNumber = tracker ? substrateOf(tracker) === 'number' : false

  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      flush
      title={tracker ? `${tracker.value?.name || 'Track'} · history` : 'History'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
      right={
        tracker ? (
          <button type="button" className="mt-s" onClick={() => openDetail(tracker.uri)}>
            The track
          </button>
        ) : null
      }
      foot={
        tracker && !readOnly && !adding ? (
          isNumber ? (
            <Btn onClick={() => setAdding(true)}>Add a past entry</Btn>
          ) : (
            <Btn variant="line" onClick={() => openDetail(tracker.uri)}>
              Write on the track
            </Btn>
          )
        ) : null
      }
    >
      {!tracker ? null : (
        <>
          <div className="mt-home-pad">
            {readOnly ? (
              <p className="mt-copy mt-dim">
                {`This track reads itself from ${tracker.value.connection.collection}. Its history is written by the sync, not by hand.`}
              </p>
            ) : null}
            {adding ? <PastDay tracker={tracker} entries={entries} now={now} onDone={() => setAdding(false)} /> : null}
            <div className="mt-flex mt-gap-3">
              <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={() => setWeeks((w) => w + 8)}>
                Show older
              </button>
              <span className="mt-caps mt-caps--s mt-dim">{`last ${weeks} weeks`}</span>
            </div>
          </div>

          {days.length === 0 ? (
            <div className="mt-home-pad">
              <Empty title="Nothing logged yet" copy="Days you log show up here, oldest first, today at the bottom." />
            </div>
          ) : (
            <Log
              days={days}
              columns="personal"
              selected={selected}
              onSelect={(id) => setSelected(id)}
              renderExpansion={(line) => {
                const entry = line.rkey
                  ? entries.find((e) => e.rkey === line.rkey)
                  : entries.find((e) => e.value?.date === line.date)
                if (readOnly) return <span className="mt-dim">Written by the sync.</span>
                return (
                  <LogEntryActions
                    tracker={tracker}
                    entry={line.type === 'milestone' ? null : entry || null}
                    item={line.item}
                    milestoneId={line.type === 'milestone' ? line.item?.milestoneId : null}
                    onDone={() => setSelected(null)}
                  />
                )
              }}
            />
          )}
        </>
      )}
    </Sheet>
  )
}
