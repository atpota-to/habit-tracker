import { useRef, useState } from 'react'
import { Search, SlidersHorizontal, X, Folder, FolderPlus, Pencil, Plus, Rocket, ChevronDown, ChevronRight } from 'lucide-react'

import PageHead from './grain/PageHead.jsx'
import Section from './grain/Section.jsx'
import Row, { Group, List } from './grain/Row.jsx'
import ScrubRow from './grain/ScrubRow.jsx'
import Comb from './grain/Comb.jsx'
import TapCounter from './grain/TapCounter.jsx'
import RunningBand from './grain/RunningBand.jsx'
import MarginJot from './grain/MarginJot.jsx'
import Toggle from './grain/Toggle.jsx'
import DayDots from './grain/DayDots.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Btn from './grain/Btn.jsx'
import EmptyState from './grain/EmptyState.jsx'
import Banner from './grain/Banner.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'

import TrackerCard from './TrackerCard.jsx'

import {
  useTrackers,
  refresh,
  useClock,
  startClock,
  stopClock,
  logNumber,
  tapToggle,
  untapToggle,
  stepCounter,
  addListEntry,
  toggleMilestone,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { openCreate, openFolder, openLogComposer, openFormComposer, openScorecard } from '../state/uiStore.js'
import { openOnboarding } from '../state/onboardingStore.js'
import { pushToast } from '../state/toastStore.js'
import { SUBSTRATE_ORDER, SUBSTRATE_META, substrateOf, inputMethodOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { todayValueScaled, allTimeMaxScaled } from '../utils/metrics.js'
import { hasConnection } from '../utils/connection.js'
import { fromStored, toStored } from '../utils/scale.js'
import { formatReading } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'
import { todayLocalDate } from '../services/trackerService.js'

// ─────────────────────────────────────────────────────────────────────────────
// HOME — the TODAY screen (docs/grain.md §F.1).
//
// Two strata and a record. The RECORD — the last seven days and how many of
// them landed — rides the page head, under the day's score, because it answers
// that same question one step out; it used to be a section at the FOOT of the
// board, which is where a screenful of trackers buried it. OPEN holds the
// trackers still wanting something today, and every one of those rows IS its
// control: a number scrubs, a rating combs, a counter taps, a clock is a band
// you hold. You log from here without opening anything. KEPT is a quiet run of
// 1u rows with the reading on the right. Below them the whole board reads as a
// column of CORE SAMPLE bands — 28 days per tracker, today at the right edge —
// which is where detail opens from. Connected trackers log themselves, so they
// never appear in OPEN.
//
// NO PULL-TO-REFRESH HERE. Every row on this screen is a pointer mechanic that
// begins with a drag (scrub, comb, tap, band, strata), all of them `pan-y` so
// the page still scrolls from on top of them — which at scroll-top means a
// half-intended drag on a row was a pull instead. The store is offline-first
// and reloads itself anyway; the Retry in the error banner is the manual path.
// ─────────────────────────────────────────────────────────────────────────────

const FILTERS = ['all', ...SUBSTRATE_ORDER]
const DAY_MS = 86400000

// A tracker "keeps" a day when it has real activity on it: numbers need a
// positive value (a toggle's explicit 0 is a logged miss, not a keep);
// time/list/dataset/game count any entry (session/page/row) that day. Projects
// carry no daily-shaped expectation, so they sit outside the score entirely.
function keptOn(tracker, entries, dateKey) {
  if (substrateOf(tracker) === 'number') {
    const e = (entries || []).find((x) => x.value?.date === dateKey)
    return (Number(e?.value?.value) || 0) > 0
  }
  return (entries || []).some((e) => e.value?.date === dateKey)
}

// The ONE predicate behind the week strip: a day's square is inked when
// anything landed on it. It mirrors DayDots exactly (which inks 'kept' and
// 'partial' alike), so the "n/7" beside the strip can never disagree with the
// squares the user is counting.
const WEEK_DOT_ON = (d) => d?.state === 'kept' || d?.state === 'partial'

// Local civil day of an ISO timestamp (milestone completions stamp a timestamp,
// not a date, and a late-night UTC day must not leak into "today").
function localDayOf(iso) {
  if (!iso) return null
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return null
  return todayLocalDate(d)
}

// Which stratum a tracker belongs to. Mirrors Quick Log's partition exactly:
// 'open' (still wants something today), 'kept' (settled today), 'hold' (nothing
// to ask of the user — connected/auto trackers log themselves, a finished
// project has no next milestone). A RUNNING clock always reads open: the row is
// how you stop it.
function classify(tracker, entries, running) {
  if (hasConnection(tracker)) return 'hold'
  const substrate = substrateOf(tracker)
  const today = todayLocalDate()

  if (substrate === 'project') {
    const rows = projectMilestoneStatus(tracker)
    if (rows.some((m) => m.done && !m.linked && localDayOf(m.doneAt) === today)) return 'kept'
    return rows.some((m) => !m.done && !m.broken) ? 'open' : 'hold'
  }
  if (substrate === 'time') {
    if (running?.trackerUri === tracker.uri) return 'open'
    return (entries || []).some((e) => e.value?.date === today) ? 'kept' : 'open'
  }
  if (substrate === 'list' || substrate === 'dataset' || substrate === 'game') {
    return (entries || []).some((e) => e.value?.date === today) ? 'kept' : 'open'
  }
  // number — an explicit 0 (a recorded miss) still settles the day.
  return todayValueScaled(entries) === undefined ? 'open' : 'kept'
}

// A scrub wants ~80 steps across the row: fewer and it's coarse, more and one
// step is worth under a pixel. Snap to a 1/2/5 × 10ⁿ figure so the typed value
// stays a round number.
function niceStep(span) {
  if (!(span > 0)) return 1
  const raw = span / 80
  const mag = 10 ** Math.floor(Math.log10(raw))
  const n = raw / mag
  const m = n >= 5 ? 5 : n >= 2 ? 2 : 1
  return Math.max(1, Math.round(m * mag))
}

// ── the OPEN mechanics ───────────────────────────────────────────────────────

// SCRUB — a number you drag along the row. Values are scaled integers
// throughout; `format`/`parse` are the only places they become words.
//
// An UNLOGGED day never prints "0" (elsewhere an explicit 0 is a recorded
// miss): the value cell speaks the row's verb in the quiet voice, the sub
// names the target instead of yesterday's stale status numbers, and the most
// recent reading becomes a GHOST NOTCH on the track — a reference to drag
// toward, not a claim about today.
function ValueRow({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit || ''
  const goal = v.goal
  const status = deriveGoalStatus(tracker, entries)
  const todayRaw = todayValueScaled(entries)
  const logged = todayRaw != null
  const todayS = todayRaw || 0

  // Only a per-day target is a notch on a per-day row: a cumulative sum/mean
  // reach goal measures a climb across days, so it can't mark this row.
  const perDayTarget =
    goal && Number.isFinite(Number(goal.targetValue)) &&
    (goal.type === 'limit' || (goal.type === 'reach' && (goal.aggregation == null || goal.aggregation === 'latest')))
      ? Number(goal.targetValue)
      : null

  // The latest reading from an EARLIER day — the ghost notch when today is
  // still empty.
  let prevS = null
  if (!logged) {
    const today = todayLocalDate()
    let bestDate = ''
    for (const e of entries || []) {
      const val = e.value
      if (!val?.date || val.date >= today) continue
      if (val.date > bestDate && Number.isFinite(Number(val.value))) {
        bestDate = val.date
        prevS = Number(val.value)
      }
    }
    if (!(prevS > 0)) prevS = null
  }

  const max = Math.max(
    perDayTarget ? Math.round(perDayTarget * 1.2) : 0,
    Math.round(allTimeMaxScaled(entries) * 1.2),
    todayS,
    toStored(10, scale),
  )

  // A per-day-target row that hasn't been logged states its ask; every other
  // shape keeps the derived status line (a streak label is never stale).
  const sub = !logged && perDayTarget
    ? `Target ${formatReading(fromStored(perDayTarget, scale), unit)}`
    : status.label || undefined

  return (
    <ScrubRow
      label={v.name || 'Untitled'}
      sub={sub}
      value={todayS}
      min={0}
      max={max}
      step={niceStep(max)}
      target={perDayTarget}
      ghosts={!logged && prevS != null && prevS !== perDayTarget ? [{ value: prevS, label: 'last' }] : []}
      unit={unit || undefined}
      fine
      placeholder={logged ? null : 'Drag to log'}
      format={(n) => formatReading(fromStored(n, scale), unit)}
      parse={(s) => {
        const n = Number(String(s).replace(/[^0-9.eE+-]/g, ''))
        return Number.isFinite(n) ? toStored(n, scale) : null
      }}
      onCommit={(n) => logNumber(tracker, n)}
      ariaLabel={`${v.name || 'Untitled'}, today's value`}
    />
  )
}

// COMB — a rating read straight off the row's teeth.
function RatingRow({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const r = v.rating || {}
  const rawMin = Number.isFinite(r.min) ? r.min : 1
  const teeth = Math.max(2, Number.isFinite(r.max) ? r.max : 5)
  const words = []
  ;(Array.isArray(r.labels) ? r.labels : []).forEach((l, i) => {
    words[rawMin + i] = l
  })
  const todayS = todayValueScaled(entries)
  const value = todayS != null ? Math.round(fromStored(todayS, scale)) : 0

  return (
    <Comb
      label={v.name || 'Untitled'}
      teeth={teeth}
      min={Math.max(1, rawMin)}
      value={value}
      words={words}
      placeholder="Rate"
      onCommit={(n) => logNumber(tracker, toStored(n, scale))}
      ariaLabel={`${v.name || 'Untitled'}, rating`}
    />
  )
}

// TAP TEMPO — one tap per rep. `onSettle` reports the running total of taps
// since mount, so the write is the DELTA since the last settle, applied through
// the store's serialized counter accumulator (no increment is ever lost).
// The typed-total path lives in the detail sheet: a total typed here would be
// indistinguishable from a burst count and could double-apply.
function CounterRow({ tracker, entries }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const step = Math.max(1, Number(v.entry?.step) || 1)
  const settled = useRef(0)
  const todayReal = fromStored(todayValueScaled(entries) || 0, scale)

  return (
    <TapCounter
      label={v.name || 'Untitled'}
      count={todayReal}
      typed={false}
      placeholder="Tap to count"
      onSettle={({ count }) => {
        const delta = count - settled.current
        settled.current = count
        if (delta > 0) stepCounter(tracker, toStored(delta * step, scale))
      }}
      ariaLabel={`${v.name || 'Untitled'}, tap to count`}
    />
  )
}

// RUNNING BAND — hold to start, tap to stop. The PDS timer singleton is the
// source of truth, so a session started on another device shows the right
// elapsed here and stops correctly from here.
function ClockRow({ tracker, entries, running }) {
  const v = tracker.value || {}
  const mine = running?.trackerUri === tracker.uri
  const categories = v.categories || []
  const goal = v.goal
  const nominalMs =
    goal?.type === 'reach' && Number(goal.targetValue) > 0 ? Number(goal.targetValue) * 1000 : undefined

  const today = todayLocalDate()
  let secs = 0
  for (const e of entries || []) if (e.value?.date === today) secs += Number(e.value?.value) || 0

  const stopNow = async () => {
    const logged = mine ? Math.max(0, Math.floor((Date.now() - Date.parse(running.startedAt)) / 1000)) : 0
    const res = await stopClock()
    if (res?.ok) pushToast(`Logged ${formatDuration(logged)}`, 'success', 2500)
  }

  return (
    <RunningBand
      label={v.name || 'Untitled'}
      category={mine ? running.category || undefined : categories[0] || undefined}
      running={mine}
      startedAt={mine ? running.startedAt : null}
      nominalMs={nominalMs}
      idleLabel={secs > 0 ? `${formatDuration(secs)} today` : 'Hold to start'}
      onStart={() => startClock(tracker, { category: categories[0] || null })}
      onStop={stopNow}
    />
  )
}

// The OPEN stratum's row for one tracker: the mechanic its substrate + input
// method calls for. Nothing here is a widget bolted onto a row — the row is it.
function OpenRow({ tracker, entries, running }) {
  const substrate = substrateOf(tracker)
  const method = inputMethodOf(tracker)
  const v = tracker.value || {}
  const name = v.name || 'Untitled'

  if (substrate === 'time') return <ClockRow tracker={tracker} entries={entries} running={running} />

  if (substrate === 'list') {
    // A Choice list picks from a fixed vocabulary — that's the composer's job.
    if (method === 'choice') {
      return <Row label={name} value="Log" onPress={() => openLogComposer(tracker.uri)} chevron />
    }
    return (
      <MarginJot
        placeholder={`${name}…`}
        ariaLabel={`Add to ${name}`}
        maxLength={3000}
        onCommit={(text) => addListEntry(tracker, { text })}
      />
    )
  }

  if (substrate === 'dataset') {
    return <Row label={name} value="Add row" onPress={() => openFormComposer(tracker.uri)} chevron />
  }
  if (substrate === 'game') {
    return <Row label={name} value="Score" onPress={() => openScorecard(tracker.uri)} chevron />
  }
  if (substrate === 'project') {
    const next = projectMilestoneStatus(tracker).find((m) => !m.done && !m.broken)
    if (!next) return null
    return (
      <Row
        label={name}
        sub={next.title}
        value="Mark done"
        onPress={() => toggleMilestone(tracker, next.id)}
      />
    )
  }

  // number
  if (method === 'toggle') {
    const done = (todayValueScaled(entries) || 0) >= 1
    return (
      <Toggle
        label={name}
        checked={done}
        onChange={(next) => (next ? tapToggle(tracker, entries) : untapToggle(tracker, entries))}
        onLabel="Done"
        offLabel="Not yet"
      />
    )
  }
  if (method === 'counter') return <CounterRow tracker={tracker} entries={entries} />
  if (method === 'rating') return <RatingRow tracker={tracker} entries={entries} />
  return <ValueRow tracker={tracker} entries={entries} />
}

// ── the page ─────────────────────────────────────────────────────────────────

export default function TrackersView() {
  const { status, trackers, entriesByTracker, folders } = useTrackers()
  const { running } = useClock()
  const [filter, setFilter] = useState('all')
  const [folderUri, setFolderUri] = useState(null)
  const [query, setQuery] = useState('')
  const [showArchived, setShowArchived] = useState(false)
  const [searchOpen, setSearchOpen] = useState(false)
  const [filterOpen, setFilterOpen] = useState(false)
  const [foldersOpen, setFoldersOpen] = useState(false)

  const active = trackers.filter((t) => !t.value?.archivedAt)
  const archived = trackers.filter((t) => !!t.value?.archivedAt)
  const selectedFolder = folders.find((f) => f.uri === folderUri) || null
  const memberSet = selectedFolder ? new Set(selectedFolder.value?.members || []) : null

  const q = query.trim().toLowerCase()
  const matches = (t) =>
    (filter === 'all' || substrateOf(t) === filter) &&
    (!memberSet || memberSet.has(t.uri)) &&
    (!q ||
      String(t.value?.name || '').toLowerCase().includes(q) ||
      String(t.value?.description || '').toLowerCase().includes(q))

  const visible = active.filter(matches)
  const archivedVisible = archived.filter(matches)

  // The store starts at 'idle' and only flips to 'loading'/'ready' once
  // initTrackers runs in Layout's effect — i.e. one render AFTER this view first
  // mounts post-auth. Treat 'idle' as loading too, otherwise that first render
  // falls through to the "No trackers yet" empty state and flashes it.
  const loading = (status === 'idle' || status === 'loading') && trackers.length === 0
  const errored = status === 'error' && trackers.length === 0

  // The week strip's population: trackers the USER can keep on a given day.
  // Projects have no daily shape and connected/auto trackers log themselves —
  // neither may deflate the record.
  const todayKey = todayLocalDate()
  const daily = active.filter((t) => substrateOf(t) !== 'project' && !hasConnection(t))

  const strata = visible.map((t) => ({
    tracker: t,
    entries: entriesByTracker[t.uri] || [],
    where: classify(t, entriesByTracker[t.uri] || [], running),
  }))
  const openList = strata.filter((s) => s.where === 'open')
  const keptList = strata.filter((s) => s.where === 'kept')
  // The note's score reads off ONE population: the trackers that still have a
  // state today (open + kept). Scoring `daily` while the detail counted
  // `openList` once put "7 of 9" beside "3 still open." — 9 − 7 = 2, and the
  // OPEN section listed 3.
  const asked = openList.length + keptList.length

  // Open trackers measurably BEHIND a goal, as against merely unlogged. They
  // are COUNTED, NEVER NAMED: a tracker name is user text of any length, and
  // this is one dim line in a 2u head — "0 of 6 kept. Sunday Morning Kitchen
  // Compost Turn’s short." wraps the block and shoves the board down the
  // screen. Nothing in the head interpolates user text now, so the sentence
  // has a known longest form ("0 of 99 kept. 99 short."). The names are in
  // NEEDS YOU an inch below.
  const shortCount = openList.filter((s) => {
    if (!['number', 'time'].includes(substrateOf(s.tracker))) return false
    const st = deriveGoalStatus(s.tracker, s.entries)
    return (st.type === 'reach' || st.type === 'streak') && !st.indeterminate && st.met === false
  }).length
  const score = `${keptList.length} of ${asked} kept.`

  // The one dim sentence, under the title: the day's score, plus whatever is
  // short if something is. It used to be a count chip in the head AND this
  // sentence under it — "0 of 2" twenty pixels above "2 still open.", two
  // spellings of the same number.
  const note =
    loading || errored
      ? 'Welcome back.'
      : trackers.length === 0
        ? 'Let’s get you set up.'
        : asked === 0
          ? 'Nothing on the clock today.'
          : openList.length === 0
            ? 'Everything kept today.'
            : shortCount
              ? `${score} ${shortCount} short.`
              : score

  const weekday = new Date().toLocaleDateString(undefined, { weekday: 'long' })

  // The last 7 local days across every daily-shaped tracker: 'kept' when they
  // all landed, 'partial' when some did, 'missed' when none did.
  const week = []
  for (let i = 6; i >= 0; i--) {
    const key = todayLocalDate(new Date(Date.now() - i * DAY_MS))
    const hits = daily.filter((t) => keptOn(t, entriesByTracker[t.uri], key)).length
    week.push({ date: key, state: daily.length > 0 && hits === daily.length ? 'kept' : hits > 0 ? 'partial' : 'missed' })
  }
  // The number beside the strip counts the squares the strip actually fills:
  // DayDots inks 'kept' AND 'partial' the same, so a count of full keeps only
  // would read "1/7" next to five filled squares. One array, one predicate.
  const weekOn = week.filter((d) => WEEK_DOT_ON(d)).length

  const filterActive = filter !== 'all'
  const closeSearch = () => {
    setSearchOpen(false)
    setQuery('')
  }

  // The week record rides the HEAD, not a section at the foot of the board: it
  // answers the same question the note does, one step out, and at the bottom it
  // sat under every tracker where a screenful of them buried it. It reads off
  // `daily`, never the filter, so it stays the whole week's record whatever the
  // board is currently showing.
  //
  // THE STRIP CARRIES NO COUNT. It had one — "4 of 7 days", the caps line the
  // old section put beside it — and under a note reading "0 of 1 kept." that
  // was two scores of the same shape stacked, one drawn and one not, which is
  // the asymmetry you notice before you read either. The head says today in
  // words and the week in marks: one sentence, one picture, and the sentence
  // describes the ringed square at the strip's right end. The number survives
  // where it's actually needed — the label a screen reader reads.
  const weekMeta =
    !loading && !errored && daily.length > 0 ? (
      <DayDots days={week} ariaLabel={`${weekOn} of the last 7 days kept`} />
    ) : undefined

  // The screen is the BOARD — nothing between the head and the trackers. The
  // old Mine/Discover segmented control spent a full 2u row on a mode switch
  // (Discover lives on the Feed tab now), and the always-open folder chip
  // strip spent another. All three tools — search, substrate filter, folders —
  // ride the head's action cluster and TOGGLE their row open; a row with an
  // active selection stays pinned open so the filter is never invisible.
  const headActions =
    trackers.length > 0 ? (
      <>
        <Btn
          iconOnly
          variant="quiet"
          icon={<Search size={16} />}
          ariaLabel="Search trackers"
          aria-pressed={searchOpen}
          onClick={() => (searchOpen ? closeSearch() : setSearchOpen(true))}
        />
        <Btn
          iconOnly
          variant="quiet"
          icon={<SlidersHorizontal size={16} />}
          ariaLabel="Filter trackers"
          aria-pressed={filterOpen || filterActive}
          onClick={() => setFilterOpen((o) => !o)}
        />
        <Btn
          iconOnly
          variant="quiet"
          icon={<Folder size={16} />}
          ariaLabel="Folders"
          aria-pressed={foldersOpen || !!folderUri}
          onClick={() => setFoldersOpen((o) => !o)}
        />
      </>
    ) : undefined

  // Archived trackers stay reachable (the detail sheet is the only place with
  // Unarchive), collapsed so they don't crowd the board. Auto-expanded when a
  // search only matches archived trackers.
  const archivedExpanded = showArchived || (!!q && visible.length === 0)

  return (
    <>
      <PageHead title={weekday} note={note} meta={weekMeta} actions={headActions} />

      {loading ? (
        <div className="g-mt-5">
          <SkeletonRows rows={4} units={4} />
        </div>
      ) : errored ? (
        <div className="g-mt-5">
          <Banner
            tone="err"
            action={
              <Btn size="sm" onClick={refresh}>
                Retry
              </Btn>
            }
          >
            Couldn’t load your trackers.
          </Banner>
        </div>
      ) : (
        <>
          {trackers.length > 0 && searchOpen && (
            <div className="g-search">
              <Search size={16} aria-hidden="true" />
              <input
                className="g-search-in"
                type="search"
                placeholder="Search trackers"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                aria-label="Search trackers"
                autoFocus
              />
              {query && (
                <Btn
                  iconOnly
                  variant="quiet"
                  icon={<X size={14} />}
                  ariaLabel="Clear search"
                  onClick={() => setQuery('')}
                />
              )}
            </div>
          )}

          {trackers.length > 0 && (filterOpen || filterActive) && (
            <ChipStrip>
              {FILTERS.map((f) => (
                <Chip key={f} selected={filter === f} onClick={() => setFilter(f)}>
                  {f === 'all' ? 'All' : SUBSTRATE_META[f].label}
                </Chip>
              ))}
            </ChipStrip>
          )}

          {/* The folder strip opens from the head's Folders tool (and stays
              pinned while a folder is selected) — always-on, it spent a 44px
              chip row on every visit to say "All". */}
          {trackers.length > 0 && (foldersOpen || folderUri) && (
            <ChipStrip>
              <Chip selected={!folderUri} onClick={() => setFolderUri(null)}>
                All
              </Chip>
              {folders.map((f) => (
                <Chip key={f.uri} selected={folderUri === f.uri} onClick={() => setFolderUri(f.uri)}>
                  {f.value?.icon ? `${f.value.icon} ` : ''}
                  {f.value?.name || 'Folder'}
                </Chip>
              ))}
              <Chip ghost icon={<FolderPlus size={13} />} ariaLabel="New folder" onClick={() => openFolder(null)} />
              {selectedFolder && (
                <Chip ghost icon={<Pencil size={12} />} onClick={() => openFolder(selectedFolder.uri)}>
                  Edit
                </Chip>
              )}
            </ChipStrip>
          )}

          {trackers.length === 0 ? (
            <EmptyState
              label="No trackers yet"
              action={
                <Btn variant="primary" icon={<Rocket size={16} />} onClick={openOnboarding}>
                  Get started
                </Btn>
              }
            >
              Pick a starter set for what you do, or build your own from scratch. Everything you track lives on your
              own PDS.
            </EmptyState>
          ) : visible.length === 0 ? (
            archivedVisible.length > 0 ? (
              <EmptyState label="Only archived">Archived trackers match. They’re in the section below.</EmptyState>
            ) : q ? (
              <EmptyState label="No match">Nothing matches “{query.trim()}”.</EmptyState>
            ) : selectedFolder ? (
              <EmptyState
                label="Empty folder"
                action={
                  <Btn icon={<Plus size={16} />} onClick={() => openFolder(selectedFolder.uri)}>
                    Add trackers
                  </Btn>
                }
              >
                This folder has nothing in it yet.
              </EmptyState>
            ) : active.length === 0 ? (
              <EmptyState label="All archived">Everything is archived. See the section below.</EmptyState>
            ) : (
              <EmptyState label="No match">No {SUBSTRATE_META[filter]?.label.toLowerCase()} trackers.</EmptyState>
            )
          ) : (
            <>
              {openList.length > 0 && (
                <Section label="Needs you">
                  <Group>
                    {openList.map((s) => (
                      <OpenRow key={s.tracker.uri} tracker={s.tracker} entries={s.entries} running={running} />
                    ))}
                  </Group>
                </Section>
              )}

              {/* ONE list of trackers, not two. A "Kept" run of name + today's
                  reading said exactly what the board below it says on every
                  row — the same eleven names and the same eleven values, 616px
                  apart, and the settled ones were the copy rendered in the
                  QUIET voice, so the day's successes read fainter than the
                  placeholders. The board carries the reading now: today is its
                  right-most cell. */}
              <Section
                label="All trackers"
                action={
                  <Btn size="sm" variant="quiet" icon={<Plus size={14} />} onClick={openCreate}>
                    New
                  </Btn>
                }
              >
                <List>
                  {visible.map((t) => (
                    <TrackerCard key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                  ))}
                </List>
              </Section>
            </>
          )}

          {archivedVisible.length > 0 && (
            <Section label="Archived">
              <Group>
                <Row
                  onPress={() => setShowArchived((o) => !o)}
                  icon={archivedExpanded ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
                  label="Archived trackers"
                  value={String(archivedVisible.length)}
                  tone="quiet"
                  aria-expanded={archivedExpanded}
                />
                {archivedExpanded &&
                  archivedVisible.map((t) => (
                    <TrackerCard key={t.uri} tracker={t} entries={entriesByTracker[t.uri] || []} />
                  ))}
              </Group>
            </Section>
          )}
        </>
      )}
    </>
  )
}
