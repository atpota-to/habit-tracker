import { useState, useEffect, useMemo, useRef } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import Empty from './mt/Empty.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { useTrackers, addTimeEntry, editTimeEntry, deleteTimeEntry, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { formatDuration } from '../utils/duration.js'
import { todayLocalDate } from '../services/trackerService.js'

/**
 * One session, by hand — MULTITRACK §H ("Time entry: start/end as Scrubs over
 * a 24h band, category words"): the page at `/profile/:actor/:nsid/:rkey/log`
 * for a time track (RecordLog.jsx picks it by the record's collection).
 *
 * Start and end are two SCRUBS over the same 24-hour band (minutes since
 * midnight, five-minute steps, read as HH:MM), so the session is dragged into
 * place rather than typed into four boxes — and each one still takes a typed
 * HH:MM, the arrow keys and Home/End. The duration underneath is derived; a
 * session that ends before it starts ran past midnight and belongs wholly to
 * the day it started (the store's rule, unchanged).
 *
 * The session to EDIT rides the opener's hint (`openTimeEntry(uri, rkey)` →
 * `{ type: 'timeEntry', uri, rkey }`); with an rkey it edits that session in
 * place and can delete it with undo, without one it adds a session (a cold
 * link opens fresh). Editing only the category or the note leaves the stored
 * seconds untouched, so a sub-minute session survives a re-save.
 */

const two = (n) => String(n).padStart(2, '0')
const MIN_STEP = 5
const DAY_MIN = 24 * 60

const fmtMin = (v) => {
  const m = ((Math.round(Number(v)) % DAY_MIN) + DAY_MIN) % DAY_MIN
  return `${two(Math.floor(m / 60))}:${two(m % 60)}`
}

/** "7:30", "07:30", "730" → minutes since midnight. null when it is not a time. */
function parseMin(raw) {
  const s = String(raw ?? '').trim()
  const m = s.match(/^(\d{1,2})\s*[:.h]?\s*(\d{2})?$/i)
  if (!m) return null
  const h = Number(m[1])
  const mi = m[2] == null ? 0 : Number(m[2])
  if (!Number.isFinite(h) || !Number.isFinite(mi) || mi > 59) return null
  return Math.min(DAY_MIN, h * 60 + mi)
}

const dayBefore = (key) => {
  const d = new Date(`${key}T00:00:00`)
  d.setDate(d.getDate() - 1)
  return todayLocalDate(d)
}

/** The form's starting values: the session being edited, else the last half hour. */
function seedFor(entry, today) {
  if (entry) {
    const v = entry.value || {}
    const started = v.startedAt || v.createdAt
    const d = started ? new Date(started) : new Date()
    const sm = d.getHours() * 60 + d.getMinutes()
    const secs = Number(v.value) || 0
    return {
      date: v.date || todayLocalDate(d),
      startMin: sm,
      endMin: sm + Math.round(secs / 60),
      category: v.choice || '',
      note: v.note || '',
    }
  }
  const now = new Date()
  const sm = now.getHours() * 60 + now.getMinutes()
  return { date: today, startMin: Math.max(0, sm - 30), endMin: sm, category: '', note: '' }
}

export default function TimeEntrySheet() {
  const uri = useRecordUri()
  const hint = useLocation().state?.hint
  const rkey = hint?.type === 'timeEntry' && hint.rkey ? hint.rkey : null
  const close = useClosePage(uri ? recordPathForUri(uri) : '/')
  const { trackers, entriesByTracker } = useTrackers()
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entry = rkey && tracker ? (entriesByTracker[tracker.uri] || []).find((e) => e.rkey === rkey) : null
  const editing = !!entry
  // Depend on PRESENCE, not identity: a session can land after the page (the
  // DID in the address still resolving; prefill then), but a background
  // resync swapping array objects must not clobber an in-progress edit.
  const hasEntry = !!entry

  const today = todayLocalDate()
  const yesterday = useMemo(() => dayBefore(today), [today])

  const initial = useRef(null)
  if (initial.current === null) initial.current = seedFor(entry, today)
  const [date, setDate] = useState(initial.current.date)
  const [startMin, setStartMin] = useState(initial.current.startMin)
  const [endMin, setEndMin] = useState(initial.current.endMin)
  const [category, setCategory] = useState(initial.current.category)
  const [note, setNote] = useState(initial.current.note)
  const [busy, setBusy] = useState(false)
  const [pickDate, setPickDate] = useState(false)
  // Whether start/end/day were edited. When editing and they were not, the
  // stored startedAt/endedAt stay exactly as they are.
  const [timeTouched, setTimeTouched] = useState(false)

  useEffect(() => {
    const s = seedFor(entry, today)
    setDate(s.date)
    setStartMin(s.startMin)
    setEndMin(s.endMin)
    setCategory(s.category)
    setNote(s.note)
    setPickDate(false)
    setTimeTouched(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, rkey, hasEntry])

  const categories = tracker?.value?.categories || []
  // Keep a stale label pickable when editing a session whose category was
  // since removed from the track (it keeps its stored label).
  const options = category && !categories.includes(category) ? [category, ...categories] : categories

  const spanMin = (((endMin - startMin) % DAY_MIN) + DAY_MIN) % DAY_MIN
  const durationSeconds = spanMin * 60
  const timeLocked = editing && !timeTouched
  const canSave = !!tracker && !!date && !busy && (timeLocked || durationSeconds > 0)

  const touchTime = (fn) => (v) => {
    setTimeTouched(true)
    fn(v)
  }

  const dayWords = [
    { id: 'today', label: 'Today' },
    { id: 'yesterday', label: 'Yesterday' },
    { id: 'other', label: 'Another day' },
  ]
  const dayValue = pickDate ? 'other' : date === today ? 'today' : date === yesterday ? 'yesterday' : 'other'

  const submit = async () => {
    if (!canSave) return
    setBusy(true)
    try {
      let res
      if (timeLocked) {
        res = await editTimeEntry(tracker, entry, { category, note })
      } else {
        const startedAt = new Date(`${date}T${fmtMin(startMin)}:00`)
        if (Number.isNaN(startedAt.getTime())) return
        const endedAt = new Date(startedAt.getTime() + durationSeconds * 1000)
        res = editing
          ? await editTimeEntry(tracker, entry, {
              startedAt: startedAt.toISOString(),
              endedAt: endedAt.toISOString(),
              category,
              note,
            })
          : await addTimeEntry(tracker, {
              startedAt: startedAt.toISOString(),
              endedAt: endedAt.toISOString(),
              category,
              note,
              durationSeconds,
            })
      }
      if (res?.ok) {
        pushToast(editing ? 'Session updated' : `Logged ${formatDuration(durationSeconds)}`, 'success', 2000)
        close()
      }
    } finally {
      setBusy(false)
    }
  }

  const remove = async () => {
    await deleteTimeEntry(tracker, entry)
    pushToast('Session deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, entry) })
    close()
  }

  const foot = tracker ? (
    <>
      {/* Back lives in the bar (§C.3); the row's quiet word is the destructive
          one, and only when there is something to destroy. */}
      {editing ? (
        <Btn variant="text" size="s" className="mt-neg" onClick={remove} disabled={busy}>
          Delete this session
        </Btn>
      ) : (
        <span />
      )}
      <Btn onClick={submit} disabled={!canSave}>
        {editing ? 'Save the session' : 'Add the session'}
      </Btn>
    </>
  ) : null

  return (
    <PageFrame title={editing ? 'Edit a session' : 'Add a session'} back="Solo" onClose={close} foot={foot} tabs={false}>
      {!tracker ? (
        <Empty
          title="No clock here"
          copy="This page writes a session to one of your own time tracks, and this address isn’t one of them."
          action={<Btn onClick={close}>Back</Btn>}
        />
      ) : (
        <>
          <Section label="When">
            <Field k="Day" as="div">
              <Words
                value={dayValue}
                onChange={(id) => {
                  setTimeTouched(true)
                  if (id === 'today') {
                    setPickDate(false)
                    setDate(today)
                  } else if (id === 'yesterday') {
                    setPickDate(false)
                    setDate(yesterday)
                  } else {
                    setPickDate(true)
                  }
                }}
                options={dayWords}
                ariaLabel="Which day"
              />
            </Field>
            {pickDate ? (
              <Field k="Date">
                <TextInput
                  type="date"
                  value={date}
                  max={today}
                  onChange={(v) => {
                    setTimeTouched(true)
                    setDate(v)
                  }}
                  disabled={busy}
                />
              </Field>
            ) : null}
          </Section>

          <Section label="Start" note="drag the row, or tap it to type">
            <Scrub
              value={startMin}
              min={0}
              max={DAY_MIN}
              step={MIN_STEP}
              tape={tracker}
              format={fmtMin}
              parse={parseMin}
              onChange={touchTime(setStartMin)}
              onCommit={touchTime(setStartMin)}
              hint="started at"
              ariaLabel="The time this session started"
            />
          </Section>

          <Section label="End">
            <Scrub
              value={endMin}
              min={0}
              max={DAY_MIN}
              step={MIN_STEP}
              tape={tracker}
              format={fmtMin}
              parse={parseMin}
              onChange={touchTime(setEndMin)}
              onCommit={touchTime(setEndMin)}
              hint="ended at"
              ariaLabel="The time this session ended"
            />
            <Group>
              <Row
                k="Duration"
                v={timeLocked ? formatDuration(Number(entry?.value?.value) || 0) : formatDuration(durationSeconds)}
                t={endMin <= startMin && spanMin > 0 ? 'past midnight' : undefined}
              />
            </Group>
          </Section>

          {options.length > 0 ? (
            <Section label="Category">
              <Words
                value={category || 'none'}
                onChange={(id) => setCategory(id === 'none' ? '' : id)}
                options={[{ id: 'none', label: 'None' }, ...options.map((c) => ({ id: c, label: c }))]}
                ariaLabel="Session category"
              />
            </Section>
          ) : null}

          <Section label="Note">
            <Field k="Note">
              <TextInput
                value={note}
                placeholder="What was this session?"
                maxLength={3000}
                onChange={setNote}
                disabled={busy}
              />
            </Field>
          </Section>
        </>
      )}
    </PageFrame>
  )
}
