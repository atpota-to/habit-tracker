// The Board Select and what goes with it (plan P6.8, D-4): which board the
// Board screen shows ("Your trackers" or one of yours), New board, and, on
// one of yours, Rename, Share to Bluesky (P6.14: its name and each public
// chart's figure as its tile shows it, through the composer, linking to
// your profile; offered only while a chart on it may be posted) and Delete
// behind its ⋯. The screen places the pieces in its tools row; the sheets
// render wherever `sheets` is put.
//
//   const board = useDashboardBoard()
//   const c = useBoardControls({ phone, board })
//   <div>{c.select}{c.newButton}{c.menu}</div>{c.sheets}
import { useCallback, useMemo, useRef, useState } from 'react'
import { Button, Icons, Menu, Select } from '../../ui'
import { useTrackers } from '../../state/trackerStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useMinute } from '../../hooks/useMinute.js'
import { boardCharts, boardName, boardOptions } from '../../utils/dashboard.js'
import { boardSharePayload } from '../../utils/shareBoard.js'
import { viewerDid, viewerSystem } from '../../utils/units.js'
import { BoardNameSheet, DeleteBoardSheet } from './BoardSheets.jsx'
import { dropUndo } from './undoToast.js'

// Move focus once the sheet that had it has closed and handed it back.
const later = (fn) => setTimeout(fn, 60)

export function useBoardControls({ phone, board }) {
  const { widgets, trackers, entriesByTracker } = useTrackers()
  const { session } = useAuth()
  const now = useMinute()
  const [sheet, setSheetState] = useState(null) // 'new' | 'rename' | { del: dashboard, count }
  const selectRef = useRef(null)
  const close = useCallback(() => setSheetState(null), [])
  // A sheet over the board takes a chart's pending Undo away first, so the
  // toast never covers what the sheet says (undoToast.js).
  const setSheet = useCallback((next) => {
    if (next) dropUndo()
    setSheetState(next)
  }, [])
  const dashboard = board.dashboard

  const select =
    board.boards.length > 0 ? (
      <Select
        ref={selectRef}
        look={phone ? 'bare' : 'outline'}
        label="Board"
        lead={phone ? undefined : 'Board'}
        value={board.boardUri}
        onChange={board.setBoard}
        options={boardOptions(board.boards)}
      />
    ) : null

  const newButton = (
    <Button variant="text" size="sm" icon={<Icons.plus size={16} />} onClick={() => setSheet('new')}>
      New board
    </Button>
  )

  // Null when no chart on it may be posted (each one off your profile, in a space, or without a figure).
  // Its figures are in your units (D-25), so a change of the Units setting composes it afresh.
  const units = `${viewerSystem()}|${viewerDid() || ''}`
  const share = useMemo(
    () => (dashboard ? boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now }) : null),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [dashboard, widgets, trackers, entriesByTracker, session, now, units],
  )
  const menu = dashboard ? (
    <Menu
      label={`More for ${boardName(dashboard)}`}
      items={[
        ...(dashboard.overLimit ? [] : [{ label: 'Rename the board', onSelect: () => setSheet('rename') }]),
        ...(share
          ? [
              {
                label: 'Share to Bluesky',
                onSelect: () => {
                  dropUndo()
                  openBskyCompose(share)
                },
              },
            ]
          : []),
        { label: 'New board', onSelect: () => setSheet('new') },
        {
          label: 'Delete the board',
          separated: true,
          onSelect: () => setSheet({ del: dashboard, count: boardCharts(dashboard, widgets).length }),
        },
      ]}
    />
  ) : null

  const sheets = (
    <>
      <BoardNameSheet
        open={sheet === 'new'}
        onClose={close}
        onDone={(d) => {
          if (!d) return
          board.setBoard(d)
          later(() => selectRef.current?.focus())
        }}
      />
      <BoardNameSheet open={sheet === 'rename'} onClose={close} dashboard={dashboard} />
      <DeleteBoardSheet
        open={!!sheet?.del}
        onClose={close}
        dashboard={sheet?.del || null}
        count={sheet?.count || 0}
        onDone={() => {
          board.setBoard('')
          later(() => (selectRef.current || document.getElementById('main'))?.focus())
        }}
      />
    </>
  )

  return { select, newButton, menu, sheets, selectRef }
}

export default useBoardControls
