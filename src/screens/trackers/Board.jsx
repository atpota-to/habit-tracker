// Trackers, the board (plan P4.2; spec §6 "Trackers, board"; artboards D5 on
// a phone, DD3 on desktop): every tracker as a tile drawn to fit what it
// tracks, grouped like the list. On a phone a tile opens the tracker's page;
// from 1000px selecting a tile opens the inspector beside the board (the
// tracker's body, compact, with its main action at the foot) and the tile
// takes the selected ring. Custom boards (D-4, P6.8) sit beside it in the
// Board Select (`?board=<rkey>`): New board, Rename, Delete, and on a board
// its charts as tiles with Add a chart and Arrange (screens/boards/).
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Board as Grid, Button, Empty, Inspector, Loading, PageBody, RowIcon, Select, Skeleton } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { TRACKERS_PATH, trackerSettingsPath, trackerPath } from '../../app/nav.js'
import { useTrackers } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTrackerGroups } from '../../hooks/useTrackerGroups.js'
import { useLiveSeconds, useTrackerClock } from '../../hooks/useTrackerClock.js'
import { countTrackers, filterGroups } from '../../utils/boardGroups.js'
import { archivedTracks } from '../../utils/trackers.js'
import { TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import { GroupSelect, ListState } from './Trackers.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import BoardTile from './BoardTile.jsx'
import { useTrackersView } from './useTrackersView.js'
import { useDashboardBoard } from '../../hooks/useDashboardBoard.js'
import { useBoardControls } from '../boards/BoardControls.jsx'
import DashboardView from '../boards/DashboardView.jsx'
import TrackerBody from '../tracker/TrackerBody.jsx'
import TrackerFoot from '../tracker/TrackerFoot.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import MissingRecord from '../shared/MissingRecord.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { closedLockOf } from '../../utils/spacesView.js'
import s from './Trackers.module.css'
import b from '../boards/Boards.module.css'

// The tile that opened the inspector, by its tracker (BoardTile marks its <li>).
function tileLink(uri) {
  if (typeof document === 'undefined' || !uri) return null
  const li = [...document.querySelectorAll('li[data-tracker-uri]')].find((el) => el.getAttribute('data-tracker-uri') === uri)
  return li?.querySelector('a, button') || null
}

/**
 * A linked board (`?board=`) that isn't in the store yet: loading (its tiles'
 * own grid, so nothing reflows when they land), offline, or a load that
 * didn't finish (useDashboardBoard's `pending`: Try again, then the way on,
 * your trackers' board).
 */
function BoardPending({ why, onDefault }) {
  if (why === 'wait') {
    return (
      <Loading label="Loading the board" className={s.empty}>
        <Grid as="div">
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} radius="var(--r-card)" height="var(--tile-skeleton-h)" className={s.tileSkeleton} />
          ))}
        </Grid>
      </Loading>
    )
  }
  return (
    <MissingRecord
      className={s.empty}
      why={why}
      title={why === 'offline' ? 'This board isn’t on this device yet' : 'This board didn’t load'}
      action={
        <Button variant="secondary" size="sm" onClick={onDefault}>
          Show your trackers
        </Button>
      }
    >
      {why === 'offline' ? 'It needs a connection to load. It opens once you’re back online.' : undefined}
    </MissingRecord>
  )
}

// A tile with the running clock's seconds when it runs on this tracker: only that tile ticks.
function LiveTile(props) {
  const liveSeconds = useLiveSeconds(props.running, props.tracker.uri)
  return <BoardTile {...props} liveSeconds={liveSeconds} />
}

const WEEKS = [
  { value: 0, label: 'This week' },
  { value: -1, label: 'Last week' },
]

export default function Board() {
  const titleId = useId()
  const phone = useIsMobile()
  const view = useTrackersView()
  const [searchOpen, setSearchOpen] = useState(false)
  const [weekOffset, setWeekOffset] = useState(0)
  const [selected, setSelected] = useState(null)
  const store = useTrackers()
  const { online } = useSync()
  const groups = useTrackerGroups(view.group)
  const now = useMinute()
  // The tiles read the running clock's seconds themselves (LiveTile), so the board doesn't render every second.
  const { running } = useTrackerClock({ tick: false })
  const inspectorTitleId = useId()
  // Where focus goes once the panel has closed: the tile that opened it, or
  // (when that tile is gone) the page.
  const returnTo = useRef(null)
  // Focus moves into the panel when a tile opens it.
  const focusPanel = useRef(false)

  const total = countTrackers(groups)
  const archivedCount = useMemo(() => archivedTracks(store.trackers).length, [store.trackers])
  const shown = filterGroups(groups, view.query)
  const ctx = useMemo(() => ({ trackers: store.trackers, entriesByTracker: store.entriesByTracker }), [store.trackers, store.entriesByTracker])
  const board = useDashboardBoard()
  const controls = useBoardControls({ phone, board })
  const dashboard = board.dashboard
  const selectedTracker = !phone && !dashboard && selected ? store.trackers.find((t) => t.uri === selected) : null
  const blocked = ListState({ status: store.status, total: total + archivedCount, query: '', onClear: null, online, phone })
  const notice = blocked ? null : loadNotice({ ...store, total: total + archivedCount, online })
  useLoadErrorCard(store.status === 'error')
  // Every tracker archived: nothing to group or chart, so only a way to boards already made.
  const allArchived = !total && !!archivedCount && !view.query.trim()

  const select = (uri) => {
    if (uri === selected) {
      document.getElementById(inspectorTitleId)?.focus({ preventScroll: true })
      return
    }
    focusPanel.current = true
    setSelected(uri)
  }
  const close = (uri = selected) => {
    // Hand focus back only when it is in the panel (or lost with it); never
    // pull it out of the search field that filtered the tile away.
    const el = typeof document !== 'undefined' ? document.activeElement : null
    const panel = document.getElementById(inspectorTitleId)?.closest('aside')
    if (!el || el === document.body || panel?.contains(el)) returnTo.current = uri || '#main'
    setSelected(null)
  }

  // A selection that no longer exists (deleted, archived, searched away) closes the panel.
  useEffect(() => {
    if (selected && !shown.some((g) => g.trackers.some((t) => t.uri === selected))) close(null)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selected, shown])

  // After the panel opens, its heading takes focus; after it closes, the tile does.
  useEffect(() => {
    if (selectedTracker && focusPanel.current) {
      focusPanel.current = false
      document.getElementById(inspectorTitleId)?.focus({ preventScroll: true })
    }
    if (!selected && returnTo.current) {
      const uri = returnTo.current
      returnTo.current = null
      const target = (uri !== '#main' && tileLink(uri)) || document.getElementById('main')
      target?.focus({ preventScroll: uri === '#main' })
    }
  }, [selected, selectedTracker, inspectorTitleId])

  // Esc closes the panel (app/keyboard.js leaves it alone while a sheet is open or a field has focus).
  useShortcuts({ Escape: () => (selectedTracker ? close() : false) }, { enabled: !!selectedTracker })

  // The default board's tools. On desktop, one row (DD3's order: Group by,
  // then Show), the Board Select first once you have a board and New board
  // last. On a phone, D5's row (This week · Grouped by) stays as drawn: the
  // Board Select and New board get a row of their own above it, and with no
  // boards yet New board waits at the end of the board. With every tracker
  // archived there is nothing to group, show or chart: only the Board Select,
  // once you have a board.
  const weekSelect = <Select look={phone ? 'bare' : 'outline'} label="Show" lead={phone ? undefined : 'Show'} value={weekOffset} onChange={setWeekOffset} options={WEEKS} />
  const tools = allArchived ? (
    controls.select && <div className={s.boardTools}>{controls.select}</div>
  ) : phone ? (
    <>
      {controls.select && (
        <div className={s.boardTools}>
          {controls.select}
          {controls.newButton}
        </div>
      )}
      <div className={s.boardTools}>
        {weekSelect}
        <GroupSelect phone group={view.group} setGroup={view.setGroup} />
      </div>
    </>
  ) : (
    <div className={s.boardTools}>
      {controls.select}
      <GroupSelect phone={false} group={view.group} setGroup={view.setGroup} />
      {weekSelect}
      {controls.newButton}
    </div>
  )

  let content
  if (view.query.trim() && !shown.length) {
    content = <ListState status="ready" total={1} query={view.query} onClear={() => view.setQuery('')} />
  } else if (!total && archivedCount) {
    // Only archived trackers: the board draws live ones, the list keeps the rest.
    content = (
      <Empty
        className={s.empty}
        title={archivedCount === 1 ? 'Your tracker is archived' : 'Every tracker is archived'}
        action={
          <Button variant="secondary" href={`${TRACKERS_PATH}${view.search ? `?${view.search}` : ''}`} linkAs={Link} state={{ openArchived: true }}>
            {archivedCount === 1 ? 'See it in the list' : 'See them in the list'}
          </Button>
        }
      >
        Unarchive one to see it here.
      </Empty>
    )
  } else {
    content = (
      <div className={s.boardGroups}>
        {shown.map((g) => {
          const headId = `${titleId}-${g.key}`
          const meta = g.state === 'done' ? `Done at ${g.doneAt || ''}`.trim() : g.meta
          return (
            <section key={g.key} aria-labelledby={g.title ? headId : undefined} aria-label={g.title ? undefined : 'Your trackers'}>
              {g.title && (
                <div className={s.boardHead}>
                  <h2 id={headId} className={s.boardTitle}>
                    {g.title}
                  </h2>
                  {meta && <span className={s.boardMeta}>{meta}</span>}
                </div>
              )}
              <Grid labelledBy={g.title ? headId : undefined} label={g.title ? undefined : 'Your trackers'}>
                {g.trackers.map((t) => (
                  <LiveTile
                    key={t.uri}
                    tracker={t}
                    entries={store.entriesByTracker[t.uri] || []}
                    now={now}
                    weekOffset={weekOffset}
                    ctx={ctx}
                    running={running}
                    phone={phone}
                    selected={selectedTracker?.uri === t.uri}
                    onSelect={phone ? undefined : select}
                  />
                ))}
              </Grid>
            </section>
          )
        })}
      </div>
    )
  }

  return (
    <Screen name="trackers-board" labelledBy={titleId}>
      <div className={s.room} data-inspector={selectedTracker ? '' : undefined}>
        <div className={s.boardCol}>
          <TrackersHeader
            view="board"
            titleId={titleId}
            phone={phone}
            query={view.query}
            setQuery={view.setQuery}
            search={view.search}
            searchOpen={searchOpen}
            setSearchOpen={setSearchOpen}
          />
          <PageBody className={s.body}>
            {phone && (
              <TrackersPhoneTop
                view="board"
                query={view.query}
                setQuery={view.setQuery}
                search={view.search}
                searchOpen={searchOpen}
                setSearchOpen={setSearchOpen}
              />
            )}
            {!blocked && !board.pending && <LoadNotice notice={notice} className={s.loadNote} />}
            {blocked ||
              (board.pending ? (
                <BoardPending why={board.pending} onDefault={() => board.setBoard('')} />
              ) : dashboard ? (
                // Search narrows a board's charts too (by their name or their tracker's).
                <DashboardView dashboard={dashboard} phone={phone} controls={controls} query={view.query} onClearQuery={() => view.setQuery('')} />
              ) : (
                <>
                  {tools}
                  {content}
                  {phone && !controls.select && !allArchived && <div className={b.addBelow}>{controls.newButton}</div>}
                  {controls.sheets}
                </>
              ))}
          </PageBody>
        </div>
        {selectedTracker && (
          <Inspector
            title={selectedTracker.value?.name || 'Tracker'}
            titleId={inspectorTitleId}
            titleFocusable
            icon={<RowIcon color={colorIdOf(selectedTracker)} icon={<TrackerGlyph tracker={selectedTracker} size={22} />} />}
            actions={
              <Button variant="secondary" size="sm" href={trackerSettingsPath(selectedTracker.uri)} linkAs={Link} aria-label={`Edit ${selectedTracker.value?.name || 'tracker'}`}>
                Edit
              </Button>
            }
            onClose={() => close()}
            // Keyed by the tracker, so the next one selected opens fresh (its month, its foot's category), not on the last one's.
            foot={<TrackerFoot key={selectedTracker.uri} tracker={selectedTracker} size="md" lock={closedLockOf(selectedTracker)} />}
          >
            <TrackerBody key={selectedTracker.uri} tracker={selectedTracker} compact headingLevel={3} locked={!!closedLockOf(selectedTracker)} />
            <Button variant="text" size="sm" href={trackerPath(selectedTracker.uri)} linkAs={Link}>
              {`Open ${selectedTracker.value?.name || 'the tracker'}’s page`}
            </Button>
          </Inspector>
        )}
      </div>
    </Screen>
  )
}
