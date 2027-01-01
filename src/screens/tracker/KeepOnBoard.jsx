// Keep on a board (P24.2, D-49): the trend you are looking at, kept as a
// chart on one of your boards. A trend is worked out and never stored; a
// board's chart is a record (`…dashboard.widget`), so this is the one step
// from Trends that writes. With one board it goes there; with several a
// sheet asks which; with none it makes a board called Charts first (the
// free limits may refuse one, in the store's words). Never offered for a
// tracker in a private space: a chart names its tracker in a public record
// (the store refuses it too).
import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Button, Icons, List, ListRow, ResponsiveSheet } from '../../ui'
import { createDashboard, createWidget, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { boardPath } from '../../app/nav.js'
import { BOARD_MAX_CHARTS, boardCharts, boardName, defaultDraft, draftFields, liveBoards } from '../../utils/dashboard.js'
import { trendChartDraft } from '../../utils/trend.js'

/** The name of the board made for a first kept chart. */
export const FIRST_BOARD_NAME = 'Charts'

export default function KeepOnBoard({ tracker, model, basis }) {
  const { dashboards, widgets } = useTrackers()
  const navigate = useNavigate()
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  // A board past the free limit is view only, and a full one takes no more.
  const boards = liveBoards(dashboards).filter((d) => !d.overLimit && boardCharts(d, widgets).length < BOARD_MAX_CHARTS)
  const name = tracker.value?.name || 'This tracker'

  const keepOn = async (board) => {
    if (busy) return
    setBusy(true)
    try {
      const target = board || (await createDashboard({ title: FIRST_BOARD_NAME }))
      if (!target) return
      const made = await createWidget(target.uri, draftFields({ ...defaultDraft(tracker), ...trendChartDraft(model, basis) }, tracker))
      if (!made) return
      pushToast(`${name} is on ${boardName(target)} now.`, 'success', 6000, { label: 'See it', onAction: () => navigate(boardPath(target.rkey)) })
    } finally {
      setBusy(false)
      setOpen(false)
    }
  }

  return (
    <>
      <Button variant="text" size="sm" icon={<Icons.plus size={16} />} busy={busy && !open} busyLabel="Keeping it" onClick={() => (boards.length > 1 ? setOpen(true) : keepOn(boards[0] || null))}>
        Keep on a board
      </Button>
      {boards.length > 1 && (
        <ResponsiveSheet open={open} onClose={() => setOpen(false)} title="Keep on which board?">
          <List label="Your boards">
            {boards.map((b) => (
              <ListRow key={b.uri} size="md" title={boardName(b)} onClick={() => keepOn(b)} chevron={false} />
            ))}
          </List>
        </ResponsiveSheet>
      )}
    </>
  )
}
