import { useEffect, useRef, useState } from 'react'

import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import Tapper from './mt/Tapper.jsx'
import Jot from './mt/Jot.jsx'
import Empty from './mt/Empty.jsx'

import {
  useTrackers,
  addListEntry,
  logNumber,
  projectMilestoneStatus,
  stepCounter,
  tapToggle,
  toggleMilestone,
  untapToggle,
} from '../state/trackerStore.js'
import { useClock, startClock, stopClock } from '../state/clockStore.js'
import {
  openCreate,
  openDetail,
  openFormComposer,
  openQuickLogEdit,
  openScorecard,
} from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'

import { HAPTIC } from './mt/constants.js'
import { haptic } from '../utils/haptics.js'
import { inputMethodOf, substrateOf } from '../constants/kinds.js'
import { hasConnection } from '../utils/connection.js'
import { formatDuration } from '../utils/duration.js'
import { fromStored, toStored, formatStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'
import { normalizeQuickLog, resolveLayout } from '../utils/quicklog.js'
import { dayName, paceFor } from '../utils/timeline.js'
import { clockReading, elapsedSeconds, writeLastClock } from '../utils/homeView.js'

// ─────────────────────────────────────────────────────────────────────────────
// MARK — the fast way to log today (docs/multitrack.md §H, the old Quick Log):
// the page at /quick-log, opened by the transport's "+ Mark".
//
// One row per track, in the order the Quick Log arrangement gives
// (`utils/quicklog.js`; a track the user hid stays hidden), and the track's own
// mechanic sits INSIDE its row: a Scrub for a figure, a Tapper for a count,
// yes/no words for a toggle, the rating's own words, a Jot for a note, a word
// for everything that needs a whole page. Nothing here has a save button —
// every mechanic writes when it settles, so the page has no action row: the
// dock under it is the tab row, and Back is the way out.
//
// The running clock is pinned first, because it is the one live thing.
// ─────────────────────────────────────────────────────────────────────────────

function useSecondTick(active) {
  const [, setTick] = useState(0)
  useEffect(() => {
    if (!active) return undefined
    const id = setInterval(() => setTick((n) => n + 1), 1000)
    return () => clearInterval(id)
  }, [active])
}

/* ---- the mechanics ------------------------------------------------------- */

function ValueCell({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const cfg = v.entry || {}
  const one = toStored(1, scale) || 1
  const stored = todayValueScaled(entries)
  const target = paceFor(tracker)
  const targetStored = target != null ? toStored(target, scale) : null
  const min = Number.isFinite(cfg.min) ? cfg.min : 0
  let max = Number.isFinite(cfg.max) ? cfg.max : null
  if (max == null) max = Math.ceil(Math.max(targetStored || 0, stored || 0, one * 10) * 1.5)
  if (max <= min) max = min + one
  const step = Number.isFinite(cfg.step) && cfg.step > 0 ? cfg.step : Math.max(1, Math.round((max - min) / 100))

  return (
    <Scrub
      value={stored == null ? min : stored}
      min={min}
      max={max}
      step={step}
      target={targetStored}
      // An unlogged day speaks its verb, and a verb takes no unit: "Drag to
      // log km" is not a sentence. The hint under it carries the unit.
      unit={stored == null ? undefined : v.unit || undefined}
      tape={tracker}
      fine={(max - min) / step > 60}
      hint={
        targetStored != null
          ? `target ${formatStored(targetStored, scale)}${v.unit ? ` ${v.unit}` : ''}`
          : v.unit
            ? `drag or type · ${v.unit}`
            : 'drag or type'
      }
      placeholder={stored == null ? 'Drag to log' : undefined}
      format={(x) => formatStored(x, scale)}
      parse={(s) => {
        const n = parseFloat(String(s).replace(/[^0-9.eE+-]/g, ''))
        return Number.isFinite(n) ? toStored(n, scale) : null
      }}
      onCommit={(n) => logNumber(tracker, n)}
      ariaLabel={`Today's figure for ${v.name || 'this track'}`}
    />
  )
}

function CounterCell({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const step = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
  const base = Math.max(0, Math.round(fromStored(todayValueScaled(entries) || 0, scale) / step))
  const [count, setCount] = useState(base)
  const written = useRef(base)
  useEffect(() => {
    setCount(base)
    written.current = base
  }, [base])

  const goal = paceFor(tracker)
  return (
    <Tapper
      count={count}
      goal={goal ? Math.round(goal / step) : undefined}
      unit={v.unit || undefined}
      label={v.name}
      onTap={setCount}
      onTotal={(n) => {
        const delta = n - written.current
        written.current = n
        setCount(n)
        if (delta) stepCounter(tracker, toStored(delta * step, scale))
      }}
      onSettle={(n) => {
        const delta = n - written.current
        written.current = n
        // The store serializes counter steps per day, so a burst of taps
        // cannot lose an increment.
        if (delta) stepCounter(tracker, toStored(delta * step, scale))
      }}
    />
  )
}

function ToggleCell({ tracker, entries }) {
  const stored = todayValueScaled(entries)
  const value = stored == null ? null : stored >= 1 ? 'yes' : 'no'
  return (
    <span className="mt-flex mt-gap-2">
      <Words
        value={value}
        ariaLabel={`Did you keep ${tracker.value?.name || 'this'} today?`}
        options={[
          { id: 'yes', label: 'Yes' },
          { id: 'no', label: 'No' },
        ]}
        onChange={(id) => {
          if (id === 'yes') tapToggle(tracker, entries)
          // A recorded miss, not an erased day: the lane draws it as the
          // outlined square and the Log counts it.
          else logNumber(tracker, 0)
        }}
      />
      {stored == null ? null : (
        // Yes and No both WRITE a record. Erasing the day — leaving no record
        // at all — is its own word, so a day logged by mistake can be taken
        // back rather than only flipped to a miss.
        <button
          type="button"
          className="mt-btn mt-btn--text mt-btn--s"
          onClick={() => untapToggle(tracker, entries)}
          aria-label={`Erase today on ${tracker.value?.name || 'this track'}`}
        >
          Erase the day
        </button>
      )}
    </span>
  )
}

function RatingCell({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const r = v.rating || {}
  const min = Number.isFinite(Number(r.min)) ? Number(r.min) : 1
  const max = Number.isFinite(Number(r.max)) ? Number(r.max) : 5
  const labels = Array.isArray(r.labels) ? r.labels : []
  const stored = todayValueScaled(entries)
  const current = stored == null ? null : String(Math.round(fromStored(stored, scale)))
  const options = []
  for (let n = min; n <= max; n++) options.push({ id: String(n), label: labels[n - min] || String(n) })
  return (
    <Words
      value={current}
      options={options}
      ariaLabel={`Rate ${v.name || 'this'} today`}
      onChange={(id) => logNumber(tracker, toStored(Number(id), scale))}
    />
  )
}

function ChoiceCell({ tracker }) {
  const vocab = Array.isArray(tracker.value?.vocabulary) ? tracker.value.vocabulary : []
  if (!vocab.length) {
    return (
      <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={() => openDetail(tracker.uri)}>
        Add words to pick from
      </button>
    )
  }
  return (
    <Words
      value={null}
      options={vocab.map((w) => ({ id: w, label: w }))}
      ariaLabel={`Log to ${tracker.value?.name || 'this track'}`}
      onChange={(choice) => addListEntry(tracker, { choice })}
    />
  )
}

function NoteCell({ tracker }) {
  const busy = useRef(false)
  return (
    <Jot
      placeholder="Write a line"
      maxLength={3000}
      ariaLabel={`Write a line to ${tracker.value?.name || 'this track'}`}
      onCommit={async (text) => {
        // A list entry APPENDS (a fresh rkey per write), so a held Enter would
        // duplicate it — unlike the idempotent per-day upserts.
        if (busy.current) return
        busy.current = true
        try {
          await addListEntry(tracker, { text })
        } finally {
          busy.current = false
        }
      }}
    />
  )
}

function TimeCell({ tracker, running, did }) {
  useSecondTick(!!running && running.trackerUri === tracker.uri)
  const mine = running?.trackerUri === tracker.uri
  const cats = Array.isArray(tracker.value?.categories) ? tracker.value.categories : []

  const stop = async () => {
    haptic(HAPTIC.clockStop)
    const logged = elapsedSeconds(running?.startedAt)
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'info', 2500)
  }

  const start = (category) => {
    haptic(HAPTIC.clockStart)
    writeLastClock(did, tracker.uri)
    startClock(tracker, { category: category || cats[0] || null })
  }

  if (mine) {
    return (
      <Btn variant="rec" size="s" onClick={stop} ariaLabel={`Stop recording ${tracker.value?.name}`}>
        {`Stop ${clockReading(elapsedSeconds(running.startedAt))}`}
      </Btn>
    )
  }
  if (cats.length > 1) {
    return (
      <Words
        value={null}
        options={cats.map((c) => ({ id: c, label: c }))}
        ariaLabel={`Start ${tracker.value?.name} on a category`}
        onChange={start}
      />
    )
  }
  return (
    <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={() => start(null)}>
      Start
    </button>
  )
}

function WordCell({ label, onClick, ariaLabel }) {
  return (
    <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={onClick} aria-label={ariaLabel}>
      {label}
    </button>
  )
}

/* ---- one track's row ----------------------------------------------------- */

function MarkRow({ tracker, entries, running, did }) {
  const v = tracker.value || {}
  const name = v.name || 'Untitled'
  const substrate = substrateOf(tracker)
  const input = inputMethodOf(tracker)

  let cell
  if (hasConnection(tracker)) {
    cell = <span className="mt-meta mt-dim">auto</span>
  } else if (substrate === 'time') {
    cell = <TimeCell tracker={tracker} running={running} did={did} />
  } else if (substrate === 'list') {
    cell = input === 'choice' ? <ChoiceCell tracker={tracker} /> : <NoteCell tracker={tracker} />
  } else if (substrate === 'dataset') {
    cell = <WordCell label="+ Row" onClick={() => openFormComposer(tracker.uri)} ariaLabel={`Add a row to ${name}`} />
  } else if (substrate === 'game') {
    cell = <WordCell label="+ Match" onClick={() => openScorecard(tracker.uri)} ariaLabel={`Score a match on ${name}`} />
  } else if (substrate === 'project') {
    const steps = projectMilestoneStatus(tracker)
    const next = steps.find((m) => !m.done && !m.broken)
    const at = next ? steps.indexOf(next) + 1 : 0
    cell = next ? (
      <WordCell label={`Mark step ${at} done`} onClick={() => toggleMilestone(tracker, next.id)} />
    ) : (
      <span className="mt-meta mt-dim">every step done</span>
    )
  } else if (input === 'toggle') {
    cell = <ToggleCell tracker={tracker} entries={entries} />
  } else if (input === 'counter') {
    cell = <CounterCell tracker={tracker} entries={entries} />
  } else if (input === 'rating') {
    cell = <RatingCell tracker={tracker} entries={entries} />
  } else {
    cell = <ValueCell tracker={tracker} entries={entries} />
  }

  return (
    <Row className="mt-home-markrow">
      <span className="mt-row-k">
        <Sw label={tracker} />
        <span className="mt-ellipsis">{name}</span>
      </span>
      <span className="mt-row-v">{cell}</span>
    </Row>
  )
}

/* ---- the page ------------------------------------------------------------ */

export default function QuickLogSheet() {
  const { trackers, entriesByTracker, preferences } = useTrackers()
  const { running } = useClock()
  const { session } = useAuth()
  const close = useClosePage('/')
  useSecondTick(!!running)

  const active = trackers.filter((t) => !t.value?.archivedAt)
  const layout = resolveLayout(normalizeQuickLog(preferences?.value?.quickLog), active)
  const byUri = Object.fromEntries(active.map((t) => [t.uri, t]))
  // A folder is an arrangement of the Quick Log, not a second screen: its
  // name heads its tracks, and they keep the place the user put them in. An
  // unnamed run is everything between two folders.
  const blocks = []
  for (const it of layout) {
    if (it.type === 'folder') {
      const tracks = (it.items || []).map((c) => byUri[c.uri]).filter(Boolean)
      if (tracks.length) blocks.push({ key: it.id, label: it.name || 'Folder', tracks })
      continue
    }
    const t = byUri[it.uri]
    if (!t) continue
    const last = blocks[blocks.length - 1]
    if (last && last.label == null) last.tracks.push(t)
    else blocks.push({ key: `run-${blocks.length}`, label: null, tracks: [t] })
  }
  const rows = blocks.flatMap((b) => b.tracks)

  const runningTracker = running ? byUri[running.trackerUri] : null
  const stop = async () => {
    haptic(HAPTIC.clockStop)
    const logged = elapsedSeconds(running?.startedAt)
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'info', 2500)
  }

  return (
    <PageFrame
      title={`Mark · ${dayName(new Date())}`}
      back="Back"
      onClose={close}
      // The running clock is this page's first row, Stop and all, so the
      // shell's strip would be a second Stop for the same clock (§C.1).
      clockStrip={false}
      right={
        rows.length > 0 ? (
          <button type="button" className="mt-s" onClick={openQuickLogEdit}>
            Edit
          </button>
        ) : null
      }
    >
      {rows.length === 0 ? (
        <Empty
          title="Nothing to log yet"
          copy="Make a track and it shows up here, with its own way of recording a day."
          action={<Btn onClick={openCreate}>+ Track</Btn>}
        />
      ) : (
        <>
          {running ? (
            <Group>
              <Row className="mt-home-markrow">
                <span className="mt-row-k">
                  <Sw label={runningTracker} />
                  <span className="mt-ellipsis">{runningTracker?.value?.name || 'Recording'}</span>
                </span>
                <span className="mt-row-v">
                  <span className="mt-flex mt-gap-2">
                    <Btn variant="rec" size="s" onClick={stop} ariaLabel="Stop the running clock">
                      {`Stop ${clockReading(elapsedSeconds(running.startedAt))}`}
                    </Btn>
                    {running.category ? <span className="mt-meta mt-dim">{running.category}</span> : null}
                  </span>
                </span>
              </Row>
            </Group>
          ) : null}

          {blocks.map((b, i) => {
            const tracks = b.tracks.filter((t) => !(running && t.uri === running.trackerUri))
            if (!tracks.length) return null
            const group = (
              <Group bare={!b.label && (i > 0 || !!running)}>
                {tracks.map((t) => (
                  <MarkRow
                    key={t.uri}
                    tracker={t}
                    entries={entriesByTracker[t.uri] || []}
                    running={running}
                    did={session?.did}
                  />
                ))}
              </Group>
            )
            return b.label ? (
              <Section key={b.key} label={b.label}>
                {group}
              </Section>
            ) : (
              <div key={b.key}>{group}</div>
            )
          })}
        </>
      )}
    </PageFrame>
  )
}
