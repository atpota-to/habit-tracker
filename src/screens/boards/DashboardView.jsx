// One of your boards on the Board screen (plan P6.8, D-4): its charts as
// tiles (D5, DD3's grid), Add a chart, Arrange (move up and down), and each
// chart's own Edit, which also removes it, with Undo. An empty board says so
// and offers its first chart. Every write is the store's dashboard and widget
// actions, offline first.
import { useEffect, useRef, useState } from 'react'
import { Board as Grid, Button, Empty, Icons } from '../../ui'
import { createWidget, dashboardByUri, deleteWidget, reorderWidgets, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { BOARD_MAX_CHARTS, boardCharts, boardName, placeChart, widgetTile } from '../../utils/dashboard.js'
import ArrangeList from './ArrangeList.jsx'
import ChartSheet from './ChartSheet.jsx'
import WidgetTile from './WidgetTile.jsx'
import s from './Boards.module.css'

// Move focus once a closing sheet has handed it back.
const later = (fn) => setTimeout(fn, 60)

/**
 * @param {{ dashboard, phone: boolean, controls: { select, menu, sheets } }} props
 *   `controls` are the Board Select's pieces (BoardControls.jsx).
 */
export default function DashboardView({ dashboard, phone, controls }) {
  const store = useTrackers()
  const [arrange, setArrange] = useState(false)
  // The chart sheet: { open, widget } (widget null adds one). Kept after close so the sheet's exit still shows its chart.
  const [sheet, setSheet] = useState({ open: false, widget: null })
  const gridRef = useRef(null)
  const addRef = useRef(null)
  const name = boardName(dashboard)
  const charts = boardCharts(dashboard, store.widgets)
  const full = charts.length >= BOARD_MAX_CHARTS
  const trackerOf = (w) => store.trackers.find((t) => t.uri === w.value?.tracker) || null

  // Another board, another arrangement.
  useEffect(() => {
    setArrange(false)
    setSheet({ open: false, widget: null })
  }, [dashboard.uri])
  // Nothing left to arrange.
  useEffect(() => {
    if (arrange && charts.length < 2) setArrange(false)
  }, [arrange, charts.length])

  const openAdd = () => setSheet({ open: true, widget: null })
  const openEdit = (w) => setSheet({ open: true, widget: w })
  const closeSheet = () => setSheet((x) => ({ ...x, open: false }))

  // Remove a chart, with Undo: the same chart made again, back in its place.
  const remove = async (w) => {
    const t = trackerOf(w)
    const heading = widgetTile(w, t, []).heading
    const order = dashboard.value?.widgets || []
    const index = Math.max(0, order.indexOf(w.uri))
    const { tracker, type, title, config } = w.value || {}
    closeSheet()
    await deleteWidget(w)
    pushToast(`Removed ${heading}`, 'info', 6000, {
      label: 'Undo',
      onAction: async () => {
        const back = await createWidget(dashboard.uri, { tracker, type, title, config })
        const d = dashboardByUri(dashboard.uri)
        if (back && d) await reorderWidgets(d, placeChart(d.value?.widgets || [], back.uri, index))
      },
    })
    // The removed tile's button is gone: focus the tile now in its place, else Add a chart.
    later(() => {
      const rows = gridRef.current?.querySelectorAll('li') || []
      const next = rows[index] || rows[index - 1]
      ;(next?.querySelector('button') || addRef.current || document.getElementById('main'))?.focus()
    })
  }

  const addButton = (extra) => (
    <Button ref={addRef} variant="secondary" size="sm" icon={<Icons.plus size={16} />} onClick={openAdd} disabled={full} className={extra}>
      Add a chart
    </Button>
  )

  let body
  if (!charts.length) {
    body = (
      <Empty
        className={s.empty}
        title={`No charts on ${name} yet`}
        action={
          <Button ref={addRef} variant="secondary" icon={<Icons.plus size={18} />} onClick={openAdd}>
            Add a chart
          </Button>
        }
      >
        A chart shows one tracker: a line of each day, bars by week or month, a calendar, or one figure.
      </Empty>
    )
  } else if (arrange) {
    body = (
      <ArrangeList
        charts={charts}
        trackers={store.trackers}
        entriesByTracker={store.entriesByTracker}
        name={name}
        onOrder={(uris) => reorderWidgets(dashboard, uris)}
        onEdit={openEdit}
      />
    )
  } else {
    body = (
      <div ref={gridRef}>
        <Grid label={name} className={s.grid}>
          {charts.map((w) => {
            const t = trackerOf(w)
            return <WidgetTile key={w.uri} widget={w} tracker={t} entries={(t && store.entriesByTracker[t.uri]) || []} phone={phone} onEdit={() => openEdit(w)} />
          })}
        </Grid>
      </div>
    )
  }

  return (
    <>
      <div className={s.tools}>
        {controls.select}
        {!phone && charts.length > 0 && addButton()}
        <span className={s.toolsEnd}>
          {charts.length > 1 && (
            <Button variant="text" size="sm" onClick={() => setArrange((a) => !a)}>
              {arrange ? 'Done' : 'Arrange'}
            </Button>
          )}
          {controls.menu}
        </span>
      </div>
      {body}
      {phone && charts.length > 0 && !arrange && <div className={s.addBelow}>{addButton()}</div>}
      <ChartSheet
        open={sheet.open}
        onClose={closeSheet}
        dashboard={dashboard}
        widget={sheet.widget}
        phone={phone}
        onRemove={remove}
      />
      {controls.sheets}
    </>
  )
}
