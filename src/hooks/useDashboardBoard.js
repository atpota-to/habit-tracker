// Which board the Board screen shows (plan P6.8, D-4): "Your trackers" (the
// default board, every tracker) or one of your custom boards, kept in the
// address as `?board=<rkey>` so a board can be linked to, reloaded and
// reached with Back.
//
//   const { boards, dashboard, boardUri, setBoard } = useDashboardBoard()
//
// `boards` are the live boards, oldest first; `dashboard` the one shown (null
// for the default board, or while a linked board has not loaded); `setBoard(uri)`
// switches ('' is the default board; a board record works too). A board that is gone (deleted here or on
// another device) falls back to the default once the store has loaded.
import { useCallback, useEffect, useMemo } from 'react'
import { useSearchParams } from 'react-router-dom'
import { useTrackers } from '../state/trackerStore.js'
import { boardForKey, liveBoards } from '../utils/dashboard.js'

export function useDashboardBoard() {
  const { dashboards, status, settledAt } = useTrackers()
  const [params, setParams] = useSearchParams()
  const key = params.get('board') || ''
  const boards = useMemo(() => liveBoards(dashboards || []), [dashboards])
  const dashboard = useMemo(() => boardForKey(boards, key), [boards, key])

  const setBoard = useCallback(
    (target) => {
      // A board's uri, or the board itself (one just made is not in `boards` until the next render).
      const d = target && typeof target === 'object' ? target : target ? boards.find((b) => b.uri === target) : null
      setParams(
        (prev) => {
          const next = new URLSearchParams(prev)
          if (d) next.set('board', d.rkey)
          else next.delete('board')
          return next
        },
        { replace: true },
      )
    },
    [boards, setParams],
  )

  // A linked board that no longer exists: back to the default board (once
  // this session's load has answered, so a cold link isn't dropped early).
  useEffect(() => {
    if (key && !dashboard && status === 'ready' && settledAt) setBoard('')
  }, [key, dashboard, status, settledAt, setBoard])

  return { boards, dashboard, boardUri: dashboard?.uri || '', setBoard, pending: !!key && !dashboard }
}

export default useDashboardBoard
