// One of your boards on the Board screen (plan P6.8, D-4): its charts as
// tiles (D5, DD3's grid), Add a chart, Arrange (move up and down), and each
// chart's own Edit, which also removes it, with Undo. An empty board says so
// and offers its first chart. Search (the header's field, `query`) narrows
// the charts by their name or their tracker's. Every write is the store's
// dashboard and widget actions, offline first.
import { useEffect, useRef, useState } from 'react'
import { Board as Grid, Button, Empty, Icons } from '../../ui'
import { createWidget, dashboardByUri, deleteWidget, reorderWidgets, useTrackers } from '../../state/trackerStore.js'
import { pushToast, useToasts } from '../../state/toastStore.js'
import { BOARD_MAX_CHARTS, boardCharts, boardName, phoneSpans, placeChart, widgetTile } from '../../utils/dashboard.js'
import { useChartModels } from '../../hooks/useChartModels.js'
import { useMinute } from '../../hooks/useMinute.js'
import ArrangeList from './ArrangeList.jsx'
import ChartSheet from './ChartSheet.jsx'
import WidgetTile from './WidgetTile.jsx'
import { dropUndo, holdUndo } from './undoToast.js'
import { boardReadOnlyWords } from '../../utils/limits.js'
import LimitNote from '../shared/LimitNote.jsx'
import s from './Boards.module.css'

const NO_ENTRIES = Object.freeze([])

// Move focus once a closing sheet has handed it back.
const later = (fn) => setTimeout(fn, 60)

// A chart's Edit button on the board, by the chart's uri.
function editButtonOf(root, uri) {
  const li = [...(root?.querySelectorAll('li[data-widget-uri]') || [])].find((el) => el.getAttribute('data-widget-uri') === uri)
  return li?.querySelector('button[aria-label^="Edit the chart"]') || null
}

// The charts as drawn, in order: the board's tiles, or Arrange's rows.
const chartRows = (root) => [...(root?.isConnected ? root.querySelectorAll('li[data-widget-uri], li[data-uri]') : [])]
// A row's Edit (a tile's, or an Arrange row's), else its first button.
const editIn = (row) => row?.querySelector('button[aria-label^="Edit"]') || row?.querySelector('button') || null

/**
 * @param {{ dashboard, phone: boolean, controls: { select, menu, sheets },
 *   query?: string, onClearQuery?: () => void }} props
 *   `controls` are the Board Select's pieces (BoardControls.jsx).
 */
export default function DashboardView({ dashboard, phone, controls, query = '', onClearQuery }) {
  const store = useTrackers()
  const toasts = useToasts()
  const now = useMinute()
  const modelOf = useChartModels(now)
  const [arrange, setArrange] = useState(false)
  // The chart sheet: { open, widget } (widget null adds one). Kept after close so the sheet's exit still shows its chart.
  const [sheet, setSheet] = useState({ open: false, widget: null })
  const gridRef = useRef(null)
  // Holds whichever is drawn, the tiles or Arrange's list, for focus after a remove.
  const bodyRef = useRef(null)
  const addRef = useRef(null)
  const doneRef = useRef(null)
  const name = boardName(dashboard)
  const charts = boardCharts(dashboard, store.widgets)
  const full = charts.length >= BOARD_MAX_CHARTS
  // Past the free limit (D-43) it is view only: no Add, Arrange or Edit.
  const viewOnly = !!dashboard.overLimit
  const trackerOf = (w) => store.trackers.find((t) => t.uri === w.value?.tracker) || null
  const entriesOf = (t) => (t && store.entriesByTracker[t.uri]) || NO_ENTRIES
  const q = query.trim().toLowerCase()
  const shown = q
    ? charts.filter((w) => {
        const t = trackerOf(w)
        return [w.value?.title, t?.value?.name].some((x) => String(x || '').toLowerCase().includes(q))
      })
    : charts

  // Another board, another arrangement.
  useEffect(() => {
    setArrange(false)
    setSheet({ open: false, widget: null })
  }, [dashboard.uri])
  // Nothing left to arrange, or a search under way (Arrange orders the whole board).
  useEffect(() => {
    if (arrange && (charts.length < 2 || q || viewOnly)) setArrange(false)
  }, [arrange, charts.length, q, viewOnly])

  // A sheet over the board takes a pending Undo away first (undoToast.js).
  // A full board says why it takes no more (the button stays focusable).
  const openAdd = () => {
    if (full) {
      pushToast(`A board holds ${BOARD_MAX_CHARTS} charts. Remove one to add another.`)
      return
    }
    dropUndo()
    setSheet({ open: true, widget: null })
  }
  const openEdit = (w) => {
    dropUndo()
    setSheet({ open: true, widget: w })
  }
  const closeSheet = () => setSheet((x) => ({ ...x, open: false }))

  // A chart just added: when the button that opened the sheet went with the
  // empty board, focus the new chart's Edit instead of leaving it on the page.
  const saved = (w) => {
    if (sheet.widget || !w?.uri) return
    later(() => {
      // Still on the closing sheet (its opener is gone, so it had nowhere to
      // hand focus back to) or already dropped to the page: move it on.
      const now = document.activeElement
      if (now && now !== document.body && now.isConnected && !now.closest('[data-overlay]')) return
      ;(editButtonOf(gridRef.current, w.uri) || addRef.current || document.getElementById('main'))?.focus()
    })
  }

  // Remove a chart, with Undo: the same chart made again, back in its place.
  const remove = async (w) => {
    const t = trackerOf(w)
    const heading = widgetTile(w, t, [], now).heading
    const order = dashboard.value?.widgets || []
    const index = Math.max(0, order.indexOf(w.uri))
    const at = Math.max(0, shown.indexOf(w))
    const { tracker, type, title, config } = w.value || {}
    closeSheet()
    await deleteWidget(w)
    const id = pushToast(`Removed ${heading}`, 'info', 6000, {
      label: 'Undo',
      onAction: async () => {
        const back = await createWidget(dashboard.uri, { tracker, type, title, config })
        const d = dashboardByUri(dashboard.uri)
        if (back && d) await reorderWidgets(d, placeChart(d.value?.widgets || [], back.uri, index))
      },
    })
    holdUndo(id)
    // The removed chart's Edit is gone: focus the Edit of the chart now in
    // its place (a tile, or a row while arranging), else the one before,
    // else Add a chart (an empty board's), else Done, else the page.
    later(() => {
      const rows = chartRows(bodyRef.current)
      const next = rows[at] || rows[at - 1]
      ;(editIn(next) || (addRef.current?.isConnected ? addRef.current : null) || doneRef.current || document.getElementById('main'))?.focus()
    })
  }

  const addButton = (extra) => (
    <Button ref={addRef} variant="secondary" size="sm" icon={<Icons.plus size={16} />} onClick={openAdd} aria-disabled={full || undefined} className={extra}>
      Add a chart
    </Button>
  )

  const spans = phone ? phoneSpans(shown.map((w) => modelOf(w, trackerOf(w), entriesOf(trackerOf(w))).wide)) : null

  let body
  if (!charts.length) {
    body = (
      <Empty
        className={s.empty}
        icon={<Icons.trend size={22} />}
        title={`No charts on ${name} yet`}
        action={viewOnly ? null : (
          <Button ref={addRef} variant="secondary" icon={<Icons.plus size={18} />} onClick={openAdd}>
            Add a chart
          </Button>
        )}
      />
    )
  } else if (q && !shown.length) {
    body = (
      <Empty
        className={s.empty}
        icon={<Icons.search size={22} />}
        title="No charts match"
        live
        action={
          onClearQuery ? (
            <Button variant="secondary" onClick={onClearQuery}>
              Clear search
            </Button>
          ) : null
        }
      >
        {`Nothing called “${query.trim()}” on ${name}.`}
      </Empty>
    )
  } else if (arrange) {
    body = (
      <div ref={bodyRef}>
        <ArrangeList
          charts={charts}
          trackers={store.trackers}
          entriesByTracker={store.entriesByTracker}
          name={name}
          onOrder={(uris) => reorderWidgets(dashboard, uris)}
          onEdit={openEdit}
        />
      </div>
    )
  } else {
    body = (
      <div
        ref={(el) => {
          gridRef.current = el
          bodyRef.current = el
        }}
      >
        <Grid label={name} className={s.grid}>
          {shown.map((w, i) => {
            const t = trackerOf(w)
            return <WidgetTile key={w.uri} widget={w} tracker={t} entries={entriesOf(t)} model={modelOf(w, t, entriesOf(t))} phone={phone} span={spans ? spans[i] : undefined} onEdit={viewOnly ? undefined : () => openEdit(w)} />
          })}
        </Grid>
      </div>
    )
  }

  // On a phone the toast sits over the end of the page: while one shows, the
  // page gets its height again below Add a chart, so the button can scroll clear.
  const toastUp = phone && toasts.length > 0

  return (
    <>
      <div className={s.tools}>
        {controls.select}
        {!phone && charts.length > 0 && !viewOnly && addButton()}
        <span className={s.toolsEnd}>
          {charts.length > 1 && !q && !viewOnly && (
            <Button ref={doneRef} variant="text" size="sm" onClick={() => setArrange((a) => !a)}>
              {arrange ? 'Done' : 'Arrange'}
            </Button>
          )}
          {controls.menu}
        </span>
      </div>
      {viewOnly && <LimitNote className={s.viewOnly}>{boardReadOnlyWords(store.room.limits?.boards ?? 0)}</LimitNote>}
      {body}
      {phone && charts.length > 0 && !arrange && !viewOnly && (
        <div className={s.addBelow} data-toast={toastUp || undefined}>
          {addButton()}
        </div>
      )}
      <ChartSheet open={sheet.open} onClose={closeSheet} dashboard={dashboard} widget={sheet.widget} phone={phone} onSaved={saved} onRemove={remove} />
      {controls.sheets}
    </>
  )
}
