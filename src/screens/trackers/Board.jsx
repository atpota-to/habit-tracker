// Trackers, the board (plan P4.2; spec §6 "Trackers, board"; artboards D5 on
// a phone, DD3 on desktop), where the Trackers place opens (D-39;
// nav.js#TRACKERS_PATH): every tracker as a tile drawn to fit what it
// tracks, grouped like the list. On a phone a tile opens the tracker's page;
// from 1000px selecting a tile opens the inspector beside the board (the
// tracker's body, compact, with its main action at the foot) and the tile
// takes the selected ring. Custom boards (D-4, P6.8) sit beside it in the
// Board Select (`?board=<rkey>`): New board, Rename, Delete, and on a board
// its charts as tiles with Add a chart and Arrange (screens/boards/).
//
// Edit (D-58, D-79; spec §10.65, §10.91) turns the board's tiles into buttons,
// each opening the pictures its tracker can be drawn as (TileSheet.jsx), and
// lets each be dragged to another place in its own group
// (hooks/useTileDrag.js, moveTile.js); Done, or Esc, turns them back. It is the
// board's own tiles alone: a custom board's charts are edited there, and last
// week always reads as days, so Edit goes back to this week. While a search
// hides some of them nothing moves.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Board as Grid, Button, Empty, Icons, Inspector, Loading, PageBody, RowIcon, Select, Skeleton } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { LIST_PATH, trackerSettingsPath, trackerPath } from '../../app/nav.js'
import { usePartsState, useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTileDrag } from '../../hooks/useTileDrag.js'
import { useTrackerGroups } from '../../hooks/useTrackerGroups.js'
import { countTrackers, filterGroups } from '../../utils/boardGroups.js'
import { archivedTracks } from '../../utils/trackers.js'
import { PastLimitNote, TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import { GroupSelect, ListState } from './Trackers.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import BoardTile from './BoardTile.jsx'
import TileSheet from './TileSheet.jsx'
import { moveTile } from './moveTile.js'
import { useTrackersView } from './useTrackersView.js'
import { useDashboardBoard } from '../../hooks/useDashboardBoard.js'
import { useBoardControls } from '../boards/BoardControls.jsx'
import DashboardView from '../boards/DashboardView.jsx'
import TrackerBody from '../tracker/TrackerBody.jsx'
import TrackerFoot from '../tracker/TrackerFoot.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import MissingRecord from '../shared/MissingRecord.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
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

// One group's tiles, in the grid that lets them be dragged while `onMove` is there.
function Tiles({ group, headId, onMove, children }) {
  const ref = useTileDrag({
    ids: group.trackers.map((t) => t.uri),
    enabled: !!onMove && group.trackers.length > 1,
    onDrop: (from, to) => onMove(group, from, to),
  })
  return (
    <Grid ref={ref} dense labelledBy={group.title ? headId : undefined} label={group.title ? undefined : 'Your trackers'}>
      {children}
    </Grid>
  )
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
  const [editing, setEditing] = useState(false)
  // The tracker whose sheet is open, and the group it was opened in (a tracker
  // in two areas has a place in each); kept while the sheet closes over it.
  const [drawing, setDrawing] = useState({ uri: null, group: null, open: false })
  const [said, setSaid] = useState('')
  const editButton = useRef(null)
  const editHintId = useId()
  const store = useTrackers()
  const online = useOnline()
  const { needsSignIn } = useAuth()
  const groups = useTrackerGroups(view.group)
  const now = useMinute()
  const inspectorTitleId = useId()
  // Where focus goes once the panel has closed: the tile that opened it, or
  // (when that tile is gone) the page.
  const returnTo = useRef(null)
  // Focus moves into the panel when a tile opens it.
  const focusPanel = useRef(false)

  const total = countTrackers(groups)
  const archivedCount = useMemo(() => archivedTracks(store.trackers).length, [store.trackers])
  const shown = filterGroups(groups, view.query)
  const partsState = usePartsState()
  const ctx = useMemo(() => ({ trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState }), [store.trackers, store.entriesByTracker, partsState])
  const board = useDashboardBoard()
  const controls = useBoardControls({ phone, board })
  const dashboard = board.dashboard
  const selectedTracker = !phone && !dashboard && selected ? store.trackers.find((t) => t.uri === selected) : null
  const blocked = ListState({ status: store.status, total: total + archivedCount, query: '', onClear: null, online, phone })
  const notice = blocked ? null : loadNotice({ ...store, total: total + archivedCount, online, ended: needsSignIn })
  useLoadErrorCard(store.status === 'error')
  // Every tracker archived: nothing to group or chart, so only a way to boards already made.
  const allArchived = !total && !!archivedCount && !view.query.trim()
  const canEdit = !dashboard && !allArchived && (total > 0 || !!view.query.trim())
  const edits = editing && canEdit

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

  // Edit, and Done in its place: one button that stays put, so focus does too.
  const edit = (on) => {
    setEditing(on)
    if (!on) return
    setWeekOffset(0)
    setSelected(null)
  }
  useEffect(() => {
    // The row around it is drawn again; a browser may drop the focus with it.
    const el = typeof document !== 'undefined' ? document.activeElement : null
    if (edits && (!el || el === document.body)) editButton.current?.focus({ preventScroll: true })
  }, [edits])
  useShortcuts({ Escape: () => (edits ? edit(false) : false) }, { enabled: edits })
  const drawn = drawing.uri ? store.trackers.find((t) => t.uri === drawing.uri) : null
  const canMove = edits && !view.query.trim()
  const move = (group, from, to) => {
    setSaid(`${group.trackers[from].value?.name || 'Untitled'} moved to ${to + 1} of ${group.trackers.length}.`)
    return moveTile(group, from, to)
  }
  const drawnIn = canMove ? groups.find((g) => g.key === drawing.group) : null
  const place = drawnIn?.trackers.findIndex((t) => t.uri === drawing.uri) ?? -1

  // The default board's tools. On desktop, one row (DD3's order: Group by,
  // then Show), the Board Select first once you have a board and New board
  // last. On a phone, D5's row (This week · Grouped by) stays as drawn: the
  // Board Select and New board get a row of their own above it, and with no
  // boards yet New board waits at the end of the board. With every tracker
  // archived there is nothing to group, show or chart: only the Board Select,
  // once you have a board. While the tiles are being edited the row says what
  // a press does and holds Done.
  const weekSelect = <Select look={phone ? 'bare' : 'outline'} label="Show" lead={phone ? undefined : 'Show'} value={weekOffset} onChange={setWeekOffset} options={WEEKS} />
  const asks = groups.some((g) => g.kind === 'checkin')
  const editHint = (
    <p id={editHintId} className={s.editHint}>
      {`Press a tile to change how it’s displayed.${canMove ? ` Hold and drag to move it${asks ? ', and its check-in asks in that order' : ''}.` : ''}`}
    </p>
  )
  const editToggle = canEdit && (
    <Button ref={editButton} variant={edits ? 'secondary' : 'text'} size="sm" aria-describedby={edits ? editHintId : undefined} onClick={() => edit(!edits)}>
      {edits ? 'Done' : phone ? 'Edit' : 'Edit tiles'}
    </Button>
  )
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
      <div className={s.boardTools} data-edits={edits || undefined}>
        {edits ? (
          editHint
        ) : (
          <>
            {weekSelect}
            <GroupSelect phone group={view.group} setGroup={view.setGroup} />
          </>
        )}
        {editToggle}
      </div>
    </>
  ) : (
    <div className={s.boardTools} data-edits={edits || undefined}>
      {edits ? (
        editHint
      ) : (
        <>
          {controls.select}
          <GroupSelect phone={false} group={view.group} setGroup={view.setGroup} />
          {weekSelect}
          {controls.newButton}
        </>
      )}
      {editToggle}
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
        icon={<Icons.folder size={22} />}
        title={archivedCount === 1 ? 'Your tracker is archived' : 'Every tracker is archived'}
        action={
          <Button variant="secondary" href={`${LIST_PATH}${view.search ? `?${view.search}` : ''}`} linkAs={Link} state={{ openArchived: true }}>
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
          // A finished check-in says when, as the list's fold does ("Done 7:12 AM"),
          // without the fold's count: its tiles are all here.
          const meta = g.state === 'done' ? `Done ${g.doneAt || ''}`.trim() : g.meta
          return (
            <section key={g.key} aria-labelledby={g.title ? headId : undefined} aria-label={g.title ? undefined : 'Your trackers'}>
              {g.title && (
                <div className={`${s.groupHead} ${s.boardHead}`}>
                  <h2 id={headId} className={s.groupTitle}>
                    {g.title}
                  </h2>
                  {meta && <span className={s.groupMeta}>{meta}</span>}
                </div>
              )}
              <Tiles group={g} headId={headId} onMove={canMove ? move : undefined}>
                {g.trackers.map((t) => (
                  <BoardTile
                    key={t.uri}
                    tracker={t}
                    entries={store.entriesByTracker[t.uri] || []}
                    now={now}
                    weekOffset={weekOffset}
                    ctx={ctx}
                    phone={phone}
                    selected={selectedTracker?.uri === t.uri}
                    onSelect={phone ? undefined : select}
                    onEdit={edits ? (uri) => setDrawing({ uri, group: g.key, open: true }) : undefined}
                  />
                ))}
              </Tiles>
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
                  {!view.query.trim() && !allArchived && <PastLimitNote />}
                  {tools}
                  {content}
                  {phone && !controls.select && !allArchived && <div className={b.addBelow}>{controls.newButton}</div>}
                  {controls.sheets}
                  <p className="sr" role="status">
                    {said}
                  </p>
                  {drawn && (
                    <TileSheet
                      tracker={drawn}
                      entries={store.entriesByTracker[drawn.uri] || []}
                      now={now}
                      ctx={ctx}
                      place={place < 0 ? null : { index: place, count: drawnIn.trackers.length, title: drawnIn.kind === 'none' ? null : drawnIn.title }}
                      onMove={(dir) => move(drawnIn, place, place + dir)}
                      open={drawing.open}
                      onClose={() => setDrawing((d) => ({ ...d, open: false }))}
                    />
                  )}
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
            foot={<TrackerFoot tracker={selectedTracker} size="md" />}
          >
            <TrackerBody tracker={selectedTracker} compact headingLevel={3} />
            <Button variant="text" size="sm" href={trackerPath(selectedTracker.uri)} linkAs={Link}>
              {`Open ${selectedTracker.value?.name || 'the tracker'}’s page`}
            </Button>
          </Inspector>
        )}
      </div>
    </Screen>
  )
}
