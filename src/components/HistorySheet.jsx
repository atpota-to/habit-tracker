import { useEffect, useMemo, useState } from 'react'

import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import Empty from './mt/Empty.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import { Log } from './mt/log/index.js'
import LogEntryActions from './LogEntryActions.jsx'

import { useTrackers, editDay, logNumber } from '../state/trackerStore.js'
import { openDetail } from '../state/uiStore.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'

import { inputMethodOf, substrateOf } from '../constants/kinds.js'
import { hasConnection } from '../utils/connection.js'
import { formatStored, toStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'
import { dayKey, dayName, logLines, paceFor, parseDayKey } from '../utils/timeline.js'
import { keptDays } from '../utils/homeView.js'

// ─────────────────────────────────────────────────────────────────────────────
// HISTORY — the Log for ONE track (docs/multitrack.md §H): the page at
// `/profile/:actor/:nsid/:rkey/history`, opened from the solo.
//
// The same grammar the Log tab reads in, scoped to a single track: eight weeks
// by default, oldest at the top, today at the bottom, a day head that counts
// what was kept, and a selected line that expands with Edit · Delete. The
// dock's action row carries the two things you do here (§C.3): show more
// weeks at the left, write a past day at the right.
//
// Number tracks own a DAY (the deterministic per-day rkey). A day with nothing
// on it is written with `logNumber(tracker, value, { date })`; a day that
// already has a figure is REWRITTEN with `editDay`, which keeps the record's
// createdAt and visibility, keeps `backfill` on imported history and does not
// fire an auto-share for a day you are only correcting. Everything else
// appends a timestamped record, and its own composer is the only place that
// can write one — so this page points at it rather than pretending.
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

/** The scaled bounds a past day's figure is written over. */
function pastBounds(tracker, entries) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const one = toStored(1, scale) || 1
  const target = paceFor(tracker)
  const targetStored = target != null ? toStored(target, scale) : null
  const cfg = v.entry || {}
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  let max = Number.isFinite(cfg.max) ? cfg.max : null
  if (max == null) max = Math.ceil(Math.max(targetStored || 0, todayValueScaled(entries) || 0, one * 10) * 1.5)
  if (max <= min) max = min + one
  const step = Number.isFinite(cfg.step) && cfg.step > 0 ? cfg.step : Math.max(1, Math.round((max - min) / 100))
  return { scale, min, max, step, target: targetStored }
}

function PastDay({ tracker, entries, now, draft, onDraft }) {
  const v = tracker.value || {}
  const input = inputMethodOf(tracker)
  const { scale, min, max, step, target } = pastBounds(tracker, entries)
  const today = dayKey(now)
  const taken = (entries || []).some((e) => e.value?.date === draft.date)

  return (
    <div className="mt-mb-3">
      <Field k="Day" as="div">
        <Words
          value={draft.date}
          onChange={(date) => onDraft({ date })}
          options={lastDays(7, now)}
          ariaLabel="Which day"
        />
      </Field>
      <Field k="Or a date">
        <TextInput type="date" value={draft.date} onChange={(date) => onDraft({ date })} max={today} label="A date" />
      </Field>
      {taken ? (
        <div className="mt-note">That day already has a figure. Saving rewrites it — a day holds one.</div>
      ) : null}

      {input === 'toggle' ? (
        <Field k="Kept" as="div">
          <Words
            value={draft.value >= 1 ? 'yes' : 'no'}
            onChange={(id) => onDraft({ value: id === 'yes' ? 1 : 0 })}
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
            value={draft.value}
            min={min}
            max={max}
            step={step}
            target={target}
            unit={v.unit || undefined}
            tape={tracker}
            fine={(max - min) / step > 60}
            format={(x) => formatStored(x, scale)}
            parse={(s) => {
              const n = parseFloat(String(s).replace(/[^0-9.eE+-]/g, ''))
              return Number.isFinite(n) ? toStored(n, scale) : null
            }}
            onChange={(value) => onDraft({ value })}
            ariaLabel={`The figure for ${v.name || 'this track'}`}
          />
        </Field>
      )}

      <Field k="Note">
        <TextInput value={draft.note} onChange={(note) => onDraft({ note })} placeholder="Optional" label="Note" />
      </Field>
    </div>
  )
}

export default function HistorySheet() {
  const uri = useRecordUri()
  // Back is the solo: pop to it when the app pushed this page, else replace.
  const close = useClosePage(uri ? recordPathForUri(uri) : '/')
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []

  const [weeks, setWeeks] = useState(8)
  const [selected, setSelected] = useState(null)
  const [draft, setDraft] = useState(null)
  const [saving, setSaving] = useState(false)
  const now = useMemo(() => new Date(), [uri]) // eslint-disable-line react-hooks/exhaustive-deps

  // The day editor sits at the top of the page and the page scrolls with the
  // document, so opening it from the foot (or from a line eight weeks down)
  // brings it into view.
  const drafting = !!draft
  useEffect(() => {
    if (drafting && typeof window !== 'undefined') window.scrollTo({ top: 0, behavior: 'smooth' })
  }, [drafting])

  // A finished day reads "1 of 1 kept"; today reads "1 of 1 so far" (§F).
  const days = useMemo(() => {
    if (!tracker) return []
    return keptDays(
      logLines([tracker], { [tracker.uri]: entries }, {
        from: dayKey(new Date(now.getTime() - weeks * WEEK_MS)),
        to: dayKey(now),
        now,
      })
    )
  }, [tracker, entries, weeks, now])

  const readOnly = tracker ? hasConnection(tracker) : false
  const isNumber = tracker ? substrateOf(tracker) === 'number' : false
  const todayKey = dayKey(now)

  // Seed the day editor from a line already on the page — the Edit word under
  // a selected line. A day that exists is edited, not re-logged.
  const editDate = (date) => {
    const existing = entries.find((e) => e.value?.date === date)
    setDraft({
      date,
      value: Number.isFinite(existing?.value?.value) ? existing.value.value : 0,
      note: existing?.value?.note || '',
    })
  }

  const write = async () => {
    if (!tracker || !draft || saving) return
    if (!draft.date || draft.date > todayKey) return
    setSaving(true)
    try {
      const existing = entries.some((e) => e.value?.date === draft.date)
      const note = draft.note.trim()
      const res = existing
        ? await editDay(tracker, draft.date, draft.value, { note })
        : await logNumber(tracker, draft.value, { date: draft.date, note: note || undefined })
      if (res?.ok !== false) setDraft(null)
    } finally {
      setSaving(false)
    }
  }

  let foot = null
  if (tracker && draft) {
    foot = (
      <>
        <Btn variant="text" onClick={() => setDraft(null)}>
          Never mind
        </Btn>
        <Btn onClick={write} disabled={saving || !draft.date || draft.date > todayKey}>
          {`${entries.some((e) => e.value?.date === draft.date) ? 'Rewrite' : 'Write'} ${dayName(parseDayKey(draft.date))}`}
        </Btn>
      </>
    )
  } else if (tracker) {
    foot = (
      <>
        <Btn variant="text" onClick={() => setWeeks((w) => w + 8)}>
          Show 8 more weeks
        </Btn>
        {readOnly ? null : isNumber ? (
          <Btn onClick={() => setDraft({ date: todayKey, value: 0, note: '' })}>Add a past entry</Btn>
        ) : (
          <Btn variant="line" onClick={() => openDetail(tracker.uri)}>
            Write on the track
          </Btn>
        )}
      </>
    )
  }

  return (
    <PageFrame
      title={tracker ? `History · ${tracker.value?.name || 'Track'}` : 'History'}
      back="Solo"
      onClose={close}
      right={
        tracker ? (
          <button type="button" className="mt-s" onClick={() => openDetail(tracker.uri)}>
            The track
          </button>
        ) : null
      }
      foot={foot}
      flush
    >
      {!tracker ? (
        <div className="mt-home-pad">
          <Empty
            title="No history here"
            copy="This page reads one of your own tracks, and this address isn’t one of them."
            action={<Btn onClick={close}>Back</Btn>}
          />
        </div>
      ) : (
        <>
          {readOnly || draft ? (
            <div className="mt-home-pad">
              {readOnly ? (
                <p className="mt-copy mt-dim">
                  {`This track reads itself from ${tracker.value.connection.collection}. Its history is written by the sync, not by hand.`}
                </p>
              ) : null}
              {draft ? (
                <PastDay
                  tracker={tracker}
                  entries={entries}
                  now={now}
                  draft={draft}
                  onDraft={(patch) => setDraft((d) => ({ ...d, ...patch }))}
                />
              ) : null}
            </div>
          ) : null}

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
                    onEditNumber={isNumber ? editDate : null}
                    onDone={() => setSelected(null)}
                  />
                )
              }}
            />
          )}
        </>
      )}
    </PageFrame>
  )
}
