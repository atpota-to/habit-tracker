import { Fragment, useCallback, useEffect, useMemo, useRef, useState } from 'react'

import { cx } from './mt/cx.js'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import Toggle2 from './mt/Toggle2.jsx'
import Words from './mt/Words.jsx'
import { Log, Ledger } from './mt/log/index.js'
import LogEntryActions from './LogEntryActions.jsx'
import RecordChooserSheet from './RecordChooserSheet.jsx'
import { CellInspector } from './TracksInspector.jsx'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import TracksTransport from './TracksTransport.jsx'

import { useChrome } from '../hooks/useChrome.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { startClock } from '../state/clockStore.js'
import {
  openDetail,
  openFormComposer,
  openHistory,
  openLogComposer,
  openQuickLog,
  openScorecard,
  openTimeEntry,
} from '../state/uiStore.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import {
  dayKey,
  dayName,
  keptOn,
  labelForWindow,
  ledgerRows,
  logLines,
  notYetToday,
  windowFor,
} from '../utils/timeline.js'
import {
  groupTracks,
  keptDays,
  ledgerCells,
  ledgerTotals,
  ledgerUnit,
  monthSpan,
  monthTitle,
  monthWindow,
  writeLastClock,
} from '../utils/homeView.js'

// ─────────────────────────────────────────────────────────────────────────────
// LOG — the same records read down the page (docs/multitrack.md §F, Log.dc.html).
//
// TIME · TRACK · ENTRY · TOTAL, grouped under a day head that counts what was
// kept. The newest line sits at the BOTTOM, above the dock, and the list opens
// scrolled there — a ledger is written towards you, not away from you. Under
// today's lines the tracks with nothing logged yet are words you can tap.
//
// At desktop widths the same month becomes the LEDGER: days down, tracks
// across, with the selected cell in the inspector (Desktop-Log.dc.html).
// ─────────────────────────────────────────────────────────────────────────────

function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

// Which sheet writes a past entry for this substrate — the same openers the
// rest of the app uses, so a Back press unwinds the way it always does.
function openPastEntry(tracker) {
  const substrate = substrateOf(tracker)
  if (substrate === 'number') return openHistory(tracker.uri)
  if (substrate === 'time') return openTimeEntry(tracker.uri)
  if (substrate === 'list') return openLogComposer(tracker.uri)
  if (substrate === 'dataset') return openFormComposer(tracker.uri)
  if (substrate === 'game') return openScorecard(tracker.uri)
  return openDetail(tracker.uri)
}

export default function LogView() {
  const { status, trackers, folders, entriesByTracker, runningTimer } = useTrackers()
  const { session } = useAuth()
  const isMobile = useIsMobile()

  const [weeksBack, setWeeksBack] = useState(0)
  const [selected, setSelected] = useState(null)
  const [trackFilter, setTrackFilter] = useState('all')
  // 'past' = which track to write a past entry on, 'time' = which clock to run.
  const [chooser, setChooser] = useState(null)
  const [filterOpen, setFilterOpen] = useState(false)
  const [cell, setCell] = useState(null)

  // A running clock grows the live line every second; otherwise the Log only
  // needs to notice the minute turning over.
  const [tick, setTick] = useState(() => Date.now())
  const live = !!runningTimer
  useEffect(() => {
    const id = setInterval(() => setTick(Date.now()), live ? 1000 : 60000)
    return () => clearInterval(id)
  }, [live])
  const now = useMemo(() => new Date(tick), [tick])

  const active = useMemo(() => trackers.filter((t) => !t.value?.archivedAt), [trackers])
  const scoped = useMemo(
    () => (trackFilter === 'all' ? active : active.filter((t) => t.uri === trackFilter)),
    [active, trackFilter]
  )

  const from = useMemo(() => {
    const week = windowFor('week', now, now)
    return dayKey(addDays(week.start, -7 * weeksBack))
  }, [now, weeksBack])

  // A finished day reads "5 of 6 kept"; today reads "2 of 6 so far"
  // (Log.dc.html). The engine writes both as "… so far".
  const days = useMemo(
    () => keptDays(logLines(scoped, entriesByTracker, { from, to: dayKey(now), now, runningTimer })),
    [scoped, entriesByTracker, from, now, runningTimer]
  )

  const notYet = useMemo(() => notYetToday(scoped, entriesByTracker, now), [scoped, entriesByTracker, now])

  /* ---- keep the newest line in view ---- */

  const atBottom = useRef(true)
  useEffect(() => {
    const onScroll = () => {
      atBottom.current = window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 48
    }
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
  }, [])

  const lastDay = days.length ? days[days.length - 1] : null
  const lastId = lastDay && lastDay.lines.length ? lastDay.lines[lastDay.lines.length - 1].id : ''
  useEffect(() => {
    if (!isMobile) return undefined
    if (!atBottom.current) return undefined
    // After the shell's own scroll reset (a parent effect), so this wins.
    const id = requestAnimationFrame(() => window.scrollTo(0, document.documentElement.scrollHeight))
    return () => cancelAnimationFrame(id)
  }, [lastId, isMobile])

  /* ---- chrome ---- */

  const monthWin = useMemo(() => monthWindow(now), [now])
  const weekWin = useMemo(() => windowFor('week', now, now), [now])
  const title = isMobile ? labelForWindow('week', weekWin) : monthTitle(monthWin, now)

  const filterOptions = useMemo(
    () => [{ id: 'all', label: 'All tracks' }, ...active.map((t) => ({ id: t.uri, label: t.value?.name || 'Untitled' }))],
    [active]
  )

  // A STRING in the dep list, not the Date: the chrome re-registers only when
  // the words change.
  const todayKept = useMemo(() => keptOn(active, entriesByTracker, dayKey(now), now), [active, entriesByTracker, now])
  const statusLine = `Now ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')} · ${dayName(now)}${
    todayKept.total ? ` · ${todayKept.kept} of ${todayKept.total} goals kept today` : ''
  }`

  const openPast = useCallback(() => setChooser('past'), [])
  const openTimePick = useCallback(() => setChooser('time'), [])

  const toggle = (
    <Toggle2
      value="log"
      ariaLabel="Reading"
      options={[
        { id: 'timeline', label: 'Timeline', to: '/' },
        { id: 'log', label: 'Log', to: '/log' },
      ]}
    />
  )
  // Log.dc.html's word row is two words — "All tracks · Filter" — not every
  // track name: seven names do not fit a 390px row. The first word reads the
  // scope (and clears it); Filter opens the names as a wrapping Words strip
  // against the row.
  const current = filterOptions.find((o) => o.id === trackFilter) || filterOptions[0]
  // The span the Ledger is showing, stated rather than offered as a control
  // there is no picker behind (Desktop-Log.dc.html reads "Sep 1 to 19").
  const ledgerSpan = monthSpan(monthWin, now)
  const filterWords = (
    <span className="mt-home-logfilter">
      <button
        type="button"
        className="mt-word"
        aria-pressed={trackFilter === 'all'}
        onClick={() => {
          setTrackFilter('all')
          setFilterOpen(false)
        }}
      >
        {trackFilter === 'all' ? 'All tracks' : current?.label || 'All tracks'}
      </button>
      <button
        type="button"
        className={cx('mt-word', filterOpen && 'mt-word--on')}
        aria-expanded={filterOpen}
        onClick={() => setFilterOpen((v) => !v)}
      >
        Filter
      </button>
      {isMobile ? null : (
        <span className="mt-caps mt-dim mt-nowrap">{ledgerSpan}</span>
      )}
      {filterOpen ? (
        <span className="mt-home-lognames">
          <Words
            value={trackFilter}
            onChange={(id) => {
              setTrackFilter(id)
              setFilterOpen(false)
            }}
            options={filterOptions}
            ariaLabel="Which tracks the Log shows"
          />
        </span>
      ) : null}
    </span>
  )

  const chrome = useMemo(
    () => ({
      // Desktop-Log.dc.html: the month and the two readings at the left, the
      // filter in the centre, the status line at the right.
      title: isMobile ? title : undefined,
      left: isMobile ? undefined : (
        <>
          <span className="mt-caps--xl mt-ink mt-nowrap">{title}</span>
          {toggle}
        </>
      ),
      centre: isMobile ? toggle : filterWords,
      right: isMobile ? null : <span className="mt-caps mt-dim mt-nowrap">{statusLine}</span>,
      act: (
        <>
          <TracksTransport onChoose={openTimePick} desktop={!isMobile} />
          {isMobile ? null : (
            <button type="button" className="mt-btn mt-btn--text mt-btn--s mt-home-pastword" onClick={openPast}>
              Add a past entry
            </button>
          )}
        </>
      ),
      // The Log and the desktop Ledger place their own columns (§C.1).
      page: isMobile ? 'flush' : 'flush insp',
      // The Log's own transport carries Stop, so the shell's running-clock
      // strip is not drawn here: Log.dc.html has none (§C.1).
      clockStrip: false,
      zoom: (
        <>
          {filterWords}
          <button type="button" className="mt-word mt-nowrap mt-home-pastword" onClick={openPast}>
            Add a past entry
          </button>
        </>
      ),
    }),
    [title, isMobile, filterOptions, trackFilter, filterOpen, openPast, openTimePick, statusLine]
  )
  useChrome(chrome)

  /* ---- a selected line's actions ---- */

  const renderExpansion = useCallback(
    (line) => {
      const tracker = trackers.find((t) => t.uri === line.trackerUri)
      if (!tracker) return null
      if (line.type === 'live') {
        return <span className="mt-dim">Recording now — stop it from the transport below.</span>
      }
      const entry = line.rkey
        ? (entriesByTracker[line.trackerUri] || []).find((e) => e.rkey === line.rkey)
        : (entriesByTracker[line.trackerUri] || []).find((e) => e.value?.date === line.date)
      return (
        <LogEntryActions
          tracker={tracker}
          entry={line.type === 'milestone' ? null : entry || null}
          item={line.item}
          milestoneId={line.type === 'milestone' ? line.item?.milestoneId : null}
          onDone={() => setSelected(null)}
        />
      )
    },
    [trackers, entriesByTracker]
  )

  /* ---- the chooser: which track ---- */

  const chooserOptions = useMemo(() => {
    const list = chooser === 'time' ? active.filter((t) => substrateOf(t) === 'time') : active
    return list.map((t) => ({
      uri: t.uri,
      name: t.value?.name || 'Untitled',
      color: t.value?.color,
      sub: chooser === 'time' ? (t.value?.categories || [])[0] || 'Time' : SUBSTRATE_META[substrateOf(t)]?.label || '',
    }))
  }, [active, chooser])

  const pickTrack = useCallback(
    (uri) => {
      const mode = chooser
      setChooser(null)
      const t = trackers.find((x) => x.uri === uri)
      if (!t) return
      if (mode === 'time') {
        writeLastClock(session?.did, uri)
        startClock(t, { category: (t.value?.categories || [])[0] || null })
        return
      }
      openPastEntry(t)
    },
    [chooser, trackers, session]
  )

  /* ---- the desktop ledger ---- */

  // The Ledger's columns read in the same order as the board's lanes (folders
  // first, in the user's order), so the two readings of one record line up.
  const columns = useMemo(() => {
    if (isMobile) return []
    const ordered = groupTracks(scoped, folders).flatMap((g) => g.tracks)
    const seen = new Set(ordered.map((t) => t.uri))
    return [...ordered, ...scoped.filter((t) => !seen.has(t.uri))]
  }, [isMobile, scoped, folders])

  const ledger = useMemo(() => {
    if (isMobile) return null
    // The unit lives in the column head ("glasses · goal 8"), so a cell is the
    // figure alone (Desktop-Log.dc.html).
    const rows = ledgerRows(columns, entriesByTracker, { window: monthWin, now }).map((r) => ({
      ...r,
      cells: r.cells.map((c, i) => ledgerCells(columns[i], [c])[0]),
    }))
    return {
      rows,
      tracks: columns.map((t) => ({ uri: t.uri, name: t.value?.name || 'Untitled', unit: ledgerUnit(t), color: t.value?.color })),
      totals: ledgerTotals(columns, entriesByTracker, { window: monthWin, now }),
    }
  }, [isMobile, columns, entriesByTracker, monthWin, now])

  const cellTracker = cell ? trackers.find((t) => t.uri === cell.trackerUri) : null

  /* ---- body ---- */

  const loading = trackers.length === 0 && (status === 'idle' || status === 'loading')

  if (loading) {
    return (
      <div className="mt-home-main">
        <TrackersSkeleton lanes={5} />
      </div>
    )
  }

  if (!isMobile) {
    return (
      <>
        <div className="mt-home-main">
            {ledger && ledger.rows.length ? (
              <Ledger
                tracks={ledger.tracks}
                rows={ledger.rows}
                totals={ledger.totals}
                selected={cell?.id || null}
                onSelect={(id, c) => setCell(cell?.id === id ? null : { ...c, id })}
              />
            ) : (
              <div className="mt-home-pad">
                <Empty
                  title="Nothing logged this month"
                  copy="Days run down the page and tracks across it. Log something and it lands in the row for today."
                  action={<Btn onClick={openQuickLog}>+ Mark</Btn>}
                />
              </div>
            )}
          <p className="mt-home-pad mt-meta mt-dim">
            Days down, tracks across. Click a cell to read it. A day holds one figure per track: logging it again
            rewrites the day.
          </p>
        </div>

        <CellInspector
          tracker={cellTracker}
          cell={cell}
          entries={cellTracker ? entriesByTracker[cellTracker.uri] || [] : []}
          now={now}
          onCleared={() => setCell(null)}
        />

        <RecordChooserSheet
          open={!!chooser}
          title={chooser === 'time' ? 'Record' : 'Add a past entry'}
          copy={
            chooser === 'time'
              ? 'Which clock should run? The one you pick is remembered on this device.'
              : 'Pick the track, then the day.'
          }
          options={chooserOptions}
          onPick={pickTrack}
          onClose={() => setChooser(null)}
        />
      </>
    )
  }

  return (
    <>
      <div className="mt-home-main mt-home-log">
        <div className="mt-home-older">
          <button type="button" className="mt-btn mt-btn--text mt-btn--s" onClick={() => setWeeksBack((w) => w + 1)}>
            Show older
          </button>
          <span className="mt-caps mt-caps--s mt-dim">
            {weeksBack === 0 ? 'this week' : `${weeksBack + 1} weeks`}
          </span>
        </div>

        {days.length === 0 ? (
          <div className="mt-home-pad">
            <Empty
              title="Nothing logged yet"
              copy="Every figure, session, note and row you record reads here, newest at the bottom."
              action={<Btn onClick={openQuickLog}>+ Mark</Btn>}
            />
          </div>
        ) : (
          <Log
            days={days}
            columns="personal"
            selected={selected}
            onSelect={(id) => setSelected(id)}
            renderExpansion={renderExpansion}
          />
        )}

        {notYet.length > 0 ? (
          <div className="mt-home-pad">
            <div className="mt-notyet">
              <span>Not yet today:</span>
              {notYet.map((t, i) => (
                <Fragment key={t.uri}>
                  <button type="button" onClick={openQuickLog} aria-label={`Log ${t.name}`}>
                    {t.name}
                  </button>
                  {i < notYet.length - 1 ? <span aria-hidden="true">·</span> : null}
                </Fragment>
              ))}
            </div>
          </div>
        ) : null}
      </div>

      <RecordChooserSheet
        open={!!chooser}
        title={chooser === 'time' ? 'Record' : 'Add a past entry'}
        copy={
          chooser === 'time'
            ? 'Which clock should run? The one you pick is remembered on this device.'
            : 'Pick the track, then the day.'
        }
        options={chooserOptions}
        onPick={pickTrack}
        onClose={() => setChooser(null)}
      />
    </>
  )
}
