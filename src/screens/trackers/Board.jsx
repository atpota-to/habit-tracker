// Trackers, the board (plan P4.2; spec §6 "Trackers, board"; artboards D5 on
// a phone, DD3 on desktop): every tracker as a tile drawn to fit what it
// tracks, grouped like the list. On a phone a tile opens the tracker's page;
// from 1000px selecting a tile opens the inspector beside the board (the
// tracker's body, compact, with its main action at the foot) and the tile
// takes the selected ring. Custom dashboards (D-4) are extra boards you can
// switch to when you have any; making and editing them is P6.8.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Board as Grid, Button, Empty, Inspector, PageBody, RowIcon, Select, Tile, TrendLine, MiniBars, HBar } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { TRACKERS_PATH, trackerSettingsPath, trackerPath } from '../../app/nav.js'
import { useTrackers } from '../../state/trackerStore.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTrackerGroups } from '../../hooks/useTrackerGroups.js'
import { useTrackerClock } from '../../hooks/useTrackerClock.js'
import { countTrackers, filterGroups } from '../../utils/boardGroups.js'
import { widgetModel, capBars } from '../../utils/charts.js'
import { archivedTracks } from '../../utils/trackers.js'
import { TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import { GroupSelect, ListState } from './Trackers.jsx'
import BoardTile from './BoardTile.jsx'
import { useTrackersView } from './useTrackersView.js'
import TrackerBody from '../tracker/TrackerBody.jsx'
import TrackerFoot from '../tracker/TrackerFoot.jsx'
import { TrackerGlyph, colorOf } from '../tracker/TrackerIcon.jsx'
import s from './Trackers.module.css'

// The tile that opened the inspector, by its tracker (BoardTile marks its <li>).
function tileLink(uri) {
  if (typeof document === 'undefined' || !uri) return null
  const li = [...document.querySelectorAll('li[data-tracker-uri]')].find((el) => el.getAttribute('data-tracker-uri') === uri)
  return li?.querySelector('a, button') || null
}

const WEEKS = [
  { value: 0, label: 'This week' },
  { value: -1, label: 'Last week' },
]

/** One chart of a custom dashboard as a tile (utils/charts.js#widgetModel). */
function WidgetTile({ widget, tracker, entries }) {
  const m = widgetModel(widget, tracker, entries)
  const b = m.body
  let chart = null
  let note
  if (b?.kind === 'days') chart = <TrendLine values={b.points.map((p) => (p.empty ? null : p.value))} label={`${m.heading}, ${m.kindWord.toLowerCase()}`} />
  else if (b?.kind === 'bars') {
    const { rows } = capBars(b.bars, 12)
    chart = <MiniBars values={rows.map((x) => (x.empty ? null : x.value))} label={`${m.heading}, ${m.kindWord.toLowerCase()}`} />
  } else if (b?.kind === 'distribution') {
    chart = <HBar segments={b.data.slice(0, 3).map((d) => ({ label: d.label || 'Other', value: d[b.valueKey] || 0 }))} label={`${m.heading} split`} />
  } else if (b?.kind === 'empty' || b?.kind === 'missing') note = b.text
  return (
    <Tile
      as="li"
      color={tracker ? colorOf(tracker) : 'grey'}
      title={m.heading}
      meta={[m.kindWord, m.scope].filter(Boolean).join(' · ')}
      value={m.headline?.value != null ? String(m.headline.value) : undefined}
      unit={m.headline?.unit || undefined}
      caption={m.headline?.sublabel || undefined}
      note={note}
      href={tracker ? trackerPath(tracker.uri) : undefined}
      linkAs={Link}
      size="lg"
    >
      {chart}
    </Tile>
  )
}

export default function Board() {
  const titleId = useId()
  const phone = useIsMobile()
  const view = useTrackersView()
  const [searchOpen, setSearchOpen] = useState(false)
  const [weekOffset, setWeekOffset] = useState(0)
  const [board, setBoard] = useState('')
  const [selected, setSelected] = useState(null)
  const store = useTrackers()
  const groups = useTrackerGroups(view.group)
  const now = useMinute()
  const { liveFor } = useTrackerClock()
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
  const dashboards = (store.dashboards || []).filter((d) => !d.value?.archivedAt)
  const dashboard = dashboards.find((d) => d.uri === board) || null
  const selectedTracker = !phone && selected ? store.trackers.find((t) => t.uri === selected) : null
  const blocked = ListState({ status: store.status, error: store.error, total: total + archivedCount, query: '', onClear: null })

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

  const tools = (
    <div className={s.boardTools}>
      {dashboards.length > 0 && (
        <Select
          look={phone ? 'bare' : 'outline'}
          label="Board"
          lead={phone ? undefined : 'Board'}
          value={board}
          onChange={setBoard}
          options={[{ value: '', label: 'Your trackers' }, ...dashboards.map((d) => ({ value: d.uri, label: d.value?.title || 'Untitled board' }))]}
        />
      )}
      {!dashboard &&
        (phone ? (
          <>
            <Select look="bare" label="Show" value={weekOffset} onChange={setWeekOffset} options={WEEKS} />
            <GroupSelect phone group={view.group} setGroup={view.setGroup} />
          </>
        ) : (
          // DD3's order: Group by, then Show.
          <>
            <GroupSelect phone={false} group={view.group} setGroup={view.setGroup} />
            <Select look="outline" label="Show" lead="Show" value={weekOffset} onChange={setWeekOffset} options={WEEKS} />
          </>
        ))}
    </div>
  )

  let content
  if (dashboard) {
    const order = dashboard.value?.widgets || []
    const widgets = (store.widgets || [])
      .filter((w) => w.value?.dashboard === dashboard.uri)
      .sort((a, b) => order.indexOf(a.uri) - order.indexOf(b.uri))
    content = widgets.length ? (
      <Grid label={dashboard.value?.title || 'Board'}>
        {widgets.map((w) => {
          const t = store.trackers.find((x) => x.uri === w.value?.tracker) || null
          return <WidgetTile key={w.uri} widget={w} tracker={t} entries={t ? store.entriesByTracker[t.uri] || [] : []} />
        })}
      </Grid>
    ) : (
      <p className={s.dashNote}>This board has no charts yet.</p>
    )
  } else if (view.query.trim() && !shown.length) {
    content = <ListState status="ready" total={1} query={view.query} onClear={() => view.setQuery('')} />
  } else if (!total && archivedCount) {
    // Only archived trackers: the board draws live ones, the list keeps the rest.
    content = (
      <Empty
        className={s.empty}
        title="All your trackers are archived"
        action={
          <Button variant="secondary" href={`${TRACKERS_PATH}${view.search ? `?${view.search}` : ''}`} linkAs={Link} state={{ openArchived: true }}>
            See them in the list
          </Button>
        }
      >
        {`Unarchive one to see it here. ${archivedCount === 1 ? 'It waits' : `All ${archivedCount} wait`} in the list's Archived group.`}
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
                  <BoardTile
                    key={t.uri}
                    tracker={t}
                    entries={store.entriesByTracker[t.uri] || []}
                    now={now}
                    weekOffset={weekOffset}
                    ctx={ctx}
                    liveSeconds={liveFor(t.uri)}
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
            {blocked || (
              <>
                {tools}
                {content}
              </>
            )}
          </PageBody>
        </div>
        {selectedTracker && (
          <Inspector
            title={selectedTracker.value?.name || 'Tracker'}
            titleId={inspectorTitleId}
            titleFocusable
            icon={<RowIcon color={colorOf(selectedTracker)} icon={<TrackerGlyph tracker={selectedTracker} size={22} />} />}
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
