import { useCallback, useEffect, useMemo, useState } from 'react'

import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import Row, { Group } from './mt/Row.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import Toggle2 from './mt/Toggle2.jsx'
import Words from './mt/Words.jsx'
import { Timeline } from './mt/timeline/index.js'
import TrackersSkeleton from './TrackersSkeleton.jsx'
import TracksTransport from './TracksTransport.jsx'
import RecordChooserSheet from './RecordChooserSheet.jsx'
import { MarkInspector } from './TracksInspector.jsx'

import { useChrome } from '../hooks/useChrome.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, refresh, logNumber, tapToggle, stepCounter } from '../state/trackerStore.js'
import { startClock } from '../state/clockStore.js'
import { openCreate, openDetail, openFolder } from '../state/uiStore.js'
import { openOnboarding } from '../state/onboardingStore.js'
import { useTimelineView, setZoom, shift, today, select } from '../state/timelineStore.js'

import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { todayValueScaled } from '../utils/metrics.js'
import {
  dayKey,
  dayName,
  formatReading,
  hoursMins,
  keptOn,
  labelForWindow,
  marksFor,
  nowX,
  windowFor,
} from '../utils/timeline.js'
import {
  ZOOM_WORDS,
  archivedTracks,
  elapsedSeconds,
  folderWords,
  groupTracks,
  laneScrub,
  matchesQuery,
  windowRange,
  writeLastClock,
} from '../utils/homeView.js'
import { formatStored } from '../utils/scale.js'

// ─────────────────────────────────────────────────────────────────────────────
// TRACKS — the multitrack (docs/multitrack.md §G "Tracks", Week.dc.html).
//
// Time runs across the screen and every tracker is a track: a ruler, one lane
// per track, an ink playhead at now with the empty future to its right. The
// screen declares its own chrome through useChrome — the window's name in the
// top bar, the Timeline | Log toggle, the transport in the dock's action row
// and Day · Week · Year in its word row — and the shell renders all of it once.
//
// Nothing here derives: `utils/timeline.js` turns entries into marks (fractions
// of a lane), `utils/homeView.js` turns a track into the bounds its today
// column drags over, and every write is the store call that substrate already
// uses. Presentation only.
// ─────────────────────────────────────────────────────────────────────────────

const hhmm = (d) => `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`

/* ==========================================================================
   The board
   ========================================================================== */

function TracksBoard({
  groups,
  win,
  now,
  marksByTrack,
  readings,
  scrubs,
  selected,
  onSelect,
  onScrub,
  onTapToday,
  rulerLabel,
  rulerLabelStyle,
}) {
  const onKeyDown = (e) => {
    if (e.defaultPrevented) return
    // Arrow keys inside a lane belong to that lane's own figure.
    if (e.target?.closest && e.target.closest('.mt-lane')) return
    if (e.key === 'ArrowLeft') {
      e.preventDefault()
      shift(-1)
    } else if (e.key === 'ArrowRight') {
      e.preventDefault()
      shift(1)
    } else if (e.key === 't' || e.key === 'T') {
      e.preventDefault()
      today()
    }
  }

  const x = nowX(win, now)

  // The board IS a <Timeline> (§E): the folder dividers ride inside it as
  // groups, so one ruler, one playhead and the pinch-to-zoom span the lot.
  const tlGroups = groups.map((g) => ({
    key: g.key,
    label: g.name || null,
    tracks: g.tracks.map((t) => ({
      uri: t.uri,
      name: t.value?.name || 'Untitled',
      reading: readings[t.uri]?.reading,
      live: readings[t.uri]?.live,
      color: t.value?.color,
      // §E.4: a value or a rating DRAGS the today column; a counter and a
      // yes-or-no TAP it. The two cannot share the column — the drag is a
      // button over it, and a button swallows the tap.
      scrub: scrubs[t.uri]?.tap ? null : scrubs[t.uri] || null,
      tapToday: !!scrubs[t.uri]?.tap,
    })),
  }))

  return (
    <div onKeyDown={onKeyDown}>
      <Timeline
        zoom={win.zoom}
        window={win}
        now={now}
        groups={tlGroups}
        marksByTrack={marksByTrack}
        selected={selected}
        onSelect={onSelect}
        onScrub={onScrub}
        onTapToday={onTapToday}
        onOpenTrack={openDetail}
        onZoom={setZoom}
        onShift={(d) => shift(d)}
        onToday={() => today()}
        rulerLabel={rulerLabel}
        rulerLabelStyle={rulerLabelStyle}
        playheadLabel={x == null ? '' : `NOW ${hhmm(now)}`}
        className={win.zoom === 'year' ? 'mt-home-year' : undefined}
      />
    </div>
  )
}

/* ==========================================================================
   The screen
   ========================================================================== */

export default function TrackersView() {
  const { status, trackers, folders, entriesByTracker, runningTimer } = useTrackers()
  const { zoom, anchor, selected } = useTimelineView()
  const isMobile = useIsMobile()
  const { session } = useAuth()
  const did = session?.did

  const [folderUri, setFolderUri] = useState(null)
  const [chooser, setChooser] = useState(false)
  // The board is the live tracks; a search narrows it by name or description
  // and the archived run hangs under it, so an archived track (and the
  // Unarchive row in its settings) is never more than two taps away.
  const [query, setQuery] = useState('')
  const [finding, setFinding] = useState(false)
  const [showArchived, setShowArchived] = useState(false)

  // The playhead re-renders once a minute; while a clock runs the live clip
  // grows with it, so the tick tightens to a second. Both intervals are
  // cleared on unmount.
  const [tick, setTick] = useState(() => Date.now())
  const live = !!runningTimer
  useEffect(() => {
    const id = setInterval(() => setTick(Date.now()), live ? 1000 : 60000)
    return () => clearInterval(id)
  }, [live])
  const now = useMemo(() => new Date(tick), [tick])

  const win = useMemo(() => windowFor(zoom, anchor, now), [zoom, anchor, now])

  const allGroups = useMemo(() => groupTracks(trackers, folders, folderUri), [trackers, folders, folderUri])
  const groups = useMemo(() => {
    if (!query.trim()) return allGroups
    return allGroups
      .map((g) => ({ ...g, tracks: g.tracks.filter((t) => matchesQuery(t, query)) }))
      .filter((g) => g.tracks.length > 0)
  }, [allGroups, query])
  const archived = useMemo(() => archivedTracks(trackers).filter((t) => matchesQuery(t, query)), [trackers, query])
  const shown = useMemo(() => groups.flatMap((g) => g.tracks), [groups])

  const marksByTrack = useMemo(() => {
    const out = {}
    for (const t of shown) {
      out[t.uri] = marksFor(t, entriesByTracker[t.uri] || [], { zoom, window: win, now, runningTimer })
    }
    return out
  }, [shown, entriesByTracker, zoom, win, now, runningTimer])

  const readings = useMemo(() => {
    const out = {}
    for (const t of shown) {
      const entries = entriesByTracker[t.uri] || []
      const isLive = runningTimer?.trackerUri === t.uri
      out[t.uri] = {
        reading: formatReading(t, entries, now),
        live: isLive ? hoursMins(elapsedSeconds(runningTimer.startedAt, now.getTime())) : null,
      }
    }
    return out
  }, [shown, entriesByTracker, now, runningTimer])

  // Only the window that holds today offers a today column to write in.
  const scrubs = useMemo(() => {
    const out = {}
    // A today COLUMN wide enough to write in exists at week zoom; a day's hour
    // column is 13px and a year's month is not a day at all.
    if (win.zoom !== 'week' || !win.cols.some((c) => c.today)) return out
    for (const t of shown) {
      const s = laneScrub(t, entriesByTracker[t.uri] || [])
      if (!s) continue
      // §E.4: a value or a rating DRAGS in the today column; a counter takes a
      // tap there (one step) and a yes-or-no a tap (it flips).
      if (s.input === 'value' || s.input === 'rating')
        // What the handle SAYS while it is dragged (Lane draws role=slider).
        out[t.uri] = { ...s, format: (x) => formatStored(x, s.scale), unit: t.value?.unit || null }
      else if (s.input === 'counter' || s.input === 'toggle') out[t.uri] = { ...s, tap: true }
    }
    return out
  }, [shown, entriesByTracker, win])

  const onScrub = useCallback(
    (uri, value) => {
      const tracker = trackers.find((t) => t.uri === uri)
      if (!tracker) return
      const entries = entriesByTracker[uri] || []
      const s = laneScrub(tracker, entries)
      if (!s) return
      if (s.input === 'toggle') {
        if (value >= 1) {
          if ((todayValueScaled(entries) || 0) < 1) tapToggle(tracker, entries)
        } else {
          // Dragging a yes/no lane to the floor RECORDS the miss (§E.2 draws it
          // as the outlined square); it never silently erases the day.
          logNumber(tracker, 0)
        }
        return
      }
      if (s.input === 'counter') {
        const delta = value - (todayValueScaled(entries) || 0)
        if (delta) stepCounter(tracker, delta)
        return
      }
      logNumber(tracker, value)
    },
    [trackers, entriesByTracker]
  )

  // A tap inside the today column (§E.4) — a counter steps by one, a yes-or-no
  // flips. The same store calls Quick Log and the Mark sheet make.
  const onTapToday = useCallback(
    (uri) => {
      const tracker = trackers.find((t) => t.uri === uri)
      if (!tracker) return
      const entries = entriesByTracker[uri] || []
      const s = laneScrub(tracker, entries)
      if (!s) return
      if (s.input === 'toggle') tapToggle(tracker, entries)
      else if (s.input === 'counter') stepCounter(tracker, s.step || 1)
    },
    [trackers, entriesByTracker]
  )

  const onSelect = useCallback((id) => select(id), [])
  const openChooser = useCallback(() => setChooser(true), [])

  /* ---- chrome ---- */

  // Week.dc.html's dim caps reading, in full: "4 of 6 kept so far". Misses are
  // counted, never scolded (§I).
  const summary = useMemo(() => {
    const { kept, total } = keptOn(trackers, entriesByTracker, dayKey(now), now)
    return total ? `${kept} of ${total} kept so far` : ''
  }, [trackers, entriesByTracker, now])
  // The phone bar carries four things where the artboard carried three (the
  // Timeline | Log pair is the only way to the other reading), so the reading
  // drops its tail there — still a count, never a scolding (§I).
  const summaryShort = useMemo(() => {
    const { kept, total } = keptOn(trackers, entriesByTracker, dayKey(now), now)
    return total ? `${kept} of ${total} kept` : ''
  }, [trackers, entriesByTracker, now])

  const title = labelForWindow(zoom, win)
  const range = windowRange(zoom, win)
  // A STRING in the dep list, not the Date: the chrome re-registers only when
  // the words change (once a minute), not on every tick.
  const statusLine = `Now ${hhmm(now)} · ${dayName(now)}${summary ? ` · ${summary}` : ''}`

  const toggle = (
    <Toggle2
      value="timeline"
      ariaLabel="Reading"
      options={[
        { id: 'timeline', label: 'Timeline', to: '/' },
        { id: 'log', label: 'Log', to: '/log' },
      ]}
    />
  )
  const zoomWords = (
    <Words
      value={zoom}
      onChange={setZoom}
      options={ZOOM_WORDS}
      ariaLabel="Zoom"
      className={isMobile ? undefined : 'mt-home-capwords'}
    />
  )

  const chrome = useMemo(
    () => ({
      // Desktop reads left→right: the window, the two readings, then the zoom
      // (Desktop-Timeline.dc.html). On a phone the zoom lives in the dock.
      title: isMobile ? title : undefined,
      left: isMobile ? undefined : (
        <>
          <span className="mt-caps--xl mt-ink mt-nowrap">{range ? `${title} · ${range}` : title}</span>
          {toggle}
        </>
      ),
      centre: isMobile ? toggle : zoomWords,
      // The reading holds the bar's right edge on both sizes: the day's count
      // on a phone (Week.dc.html), the whole status line on desktop
      // (Desktop-Timeline.dc.html). "+ Track" is the boxed word beside it, as
      // the artboard draws it and as Leagues and Charts draw theirs.
      right: isMobile ? (
        <>
          {summaryShort ? <span className="mt-caps mt-dim mt-ellipsis">{summaryShort}</span> : null}
          <Btn variant="line" size="s" onClick={openCreate}>
            + Track
          </Btn>
        </>
      ) : (
        <span className="mt-caps mt-dim mt-nowrap">{statusLine}</span>
      ),
      act: <TracksTransport onChoose={openChooser} desktop={!isMobile} />,
      zoom: zoomWords,
      // The board places its own columns and bleeds to both edges, and the
      // inspector is the page's second column (§C.1, §C.2).
      page: 'flush insp',
      // The transport under the board already carries Stop for whatever
      // clock is running, so the shell's strip would be a second Stop for
      // the same clock. Week.dc.html draws none (§C.1).
      clockStrip: false,
    }),
    [title, range, summary, summaryShort, statusLine, isMobile, zoom, openChooser]
  )
  useChrome(chrome)

  /* ---- the selected mark ---- */

  const picked = useMemo(() => {
    if (!selected) return { tracker: null, mark: null }
    for (const t of shown) {
      const m = (marksByTrack[t.uri] || []).find((x) => x.id === selected)
      if (m) return { tracker: t, mark: m }
    }
    return { tracker: null, mark: null }
  }, [selected, shown, marksByTrack])

  // With no mark selected the inspector still reads a track: the one the
  // clock is running on, else the first on the board (§C.2).
  const standing = useMemo(
    () => (runningTimer ? shown.find((t) => t.uri === runningTimer.trackerUri) : null) || shown[0] || null,
    [shown, runningTimer],
  )

  /* ---- the time tracks the Record button can arm ---- */

  const timeOptions = useMemo(
    () =>
      trackers
        .filter((t) => substrateOf(t) === 'time' && !t.value?.archivedAt)
        .map((t) => ({
          uri: t.uri,
          name: t.value?.name || 'Untitled',
          color: t.value?.color,
          sub: (t.value?.categories || [])[0] || SUBSTRATE_META.time?.label || 'Time',
        })),
    [trackers]
  )

  const pickTimeTrack = (uri) => {
    setChooser(false)
    const tracker = trackers.find((t) => t.uri === uri)
    if (!tracker) return
    writeLastClock(did, uri)
    startClock(tracker, { category: (tracker.value?.categories || [])[0] || null })
  }

  /* ---- body ---- */

  const loading = trackers.length === 0 && (status === 'idle' || status === 'loading')
  const words = folderWords(folders)
  // Week.dc.html heads the column "Track"; the wider Desktop-Timeline board
  // has room for the plural.
  const rulerLabel = isMobile ? 'Track' : 'Tracks'
  // Desktop-Timeline.dc.html dates every column; the phone has room only for
  // the first and today, which is what the window itself names.
  const rulerLabelStyle = isMobile ? 'auto' : 'long'

  let body
  if (loading) {
    body = <TrackersSkeleton lanes={6} />
  } else if (status === 'error' && trackers.length === 0) {
    body = (
      <div className="mt-home-pad">
        <Empty
          title="Could not read your tracks"
          copy="The last change is still queued. Everything you logged offline is safe."
          action={<Btn onClick={() => refresh()}>Try again</Btn>}
        />
      </div>
    )
  } else if (trackers.length === 0) {
    body = (
      <div className="mt-home-pad">
        <Empty
          title="No tracks yet"
          copy="A track is one thing you record — minutes, a figure, a note, a row. Everything you log lives in your own repo."
          action={<Btn onClick={openCreate}>+ Track</Btn>}
        />
        <Group>
          <Row k="Not sure" v="Start from a set someone already uses" t="›" onClick={openOnboarding} />
        </Group>
      </div>
    )
  } else if (shown.length === 0 && query.trim()) {
    body = (
      <div className="mt-home-pad">
        <Empty
          title="No track by that name"
          copy={`Nothing live matches \u201c${query.trim()}\u201d. Archived tracks are listed under the board.`}
          action={<Btn variant="line" onClick={() => setQuery('')}>Clear the search</Btn>}
        />
      </div>
    )
  } else if (shown.length === 0) {
    body = (
      <div className="mt-home-pad">
        <Empty title="Nothing in this folder" copy="Add tracks to it from the folder sheet, or read them all." />
      </div>
    )
  } else {
    body = (
      <TracksBoard
        groups={groups}
        win={win}
        now={now}
        marksByTrack={marksByTrack}
        readings={readings}
        scrubs={scrubs}
        selected={selected}
        onSelect={onSelect}
        onScrub={onScrub}
        onTapToday={onTapToday}
        rulerLabel={rulerLabel}
        rulerLabelStyle={rulerLabelStyle}
      />
    )
  }

  return (
    <>
      <div className="mt-home-main">
          {trackers.length > 0 ? (
            <div className="mt-home-filter">
              {words.length > 1 ? (
                <Words
                  value={folderUri || 'all'}
                  onChange={(id) => setFolderUri(id === 'all' ? null : id)}
                  options={words}
                  ariaLabel="Folder"
                />
              ) : (
                <span className="mt-caps mt-caps--s mt-dim">All tracks</span>
              )}
              <span className="mt-home-filter-r">
                <button
                  type="button"
                  className="mt-btn mt-btn--text mt-btn--s mt-home-pastword"
                  onClick={() => {
                    setFinding((f) => {
                      if (f) setQuery('')
                      return !f
                    })
                  }}
                  aria-expanded={finding}
                >
                  {finding ? 'Close the search' : 'Find a track'}
                </button>
                {finding ? null : (
                  <button
                    type="button"
                    className="mt-btn mt-btn--text mt-btn--s mt-home-pastword"
                    onClick={() => openFolder(folderUri)}
                  >
                    {folderUri ? 'Edit the folder' : '+ Folder'}
                  </button>
                )}
              </span>
            </div>
          ) : null}
        {finding ? (
          <div className="mt-home-pad">
            <Field k="Find">
              <TextInput
                value={query}
                onChange={setQuery}
                placeholder="A name or a description"
                label="Find a track by name or description"
                autoFocus
              />
            </Field>
          </div>
        ) : null}
        {body}
        {archived.length > 0 ? (
          <div className="mt-home-pad">
            <Group>
              <Row
                k="Archived"
                v={`${archived.length} ${archived.length === 1 ? 'track' : 'tracks'}`}
                t={showArchived ? 'Hide them' : 'Show them'}
                onClick={() => setShowArchived((v) => !v)}
                aria-expanded={showArchived}
                note={showArchived ? undefined : 'They keep every record. Open one to read it or bring it back.'}
              />
              {showArchived
                ? archived.map((t) => (
                    <Row
                      key={t.uri}
                      k={SUBSTRATE_META[substrateOf(t)]?.label || ''}
                      v={t.value?.name || 'Untitled'}
                      swatch={t.value?.color}
                      t="›"
                      onClick={() => openDetail(t.uri)}
                      ariaLabel={`Open ${t.value?.name || 'this archived track'}`}
                    />
                  ))
                : null}
            </Group>
          </div>
        ) : null}
      </div>

      {!isMobile || selected ? (
        <MarkInspector
          tracker={picked.tracker}
          mark={picked.mark}
          entries={picked.tracker ? entriesByTracker[picked.tracker.uri] || [] : []}
          fallback={standing}
          fallbackEntries={standing ? entriesByTracker[standing.uri] || [] : []}
          now={now}
          onCleared={() => select(null)}
        />
      ) : (
        <span />
      )}

      <RecordChooserSheet
        open={chooser}
        title="Record"
        copy="Which clock should run? The one you pick is remembered on this device."
        options={timeOptions}
        onPick={pickTimeTrack}
        onClose={() => setChooser(false)}
      />
    </>
  )
}
