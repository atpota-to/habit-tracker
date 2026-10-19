// A finished match, corrected (P6.6; History's Edit on a game, data-map
// §2.3): its scorecard (rounds edited or deleted with Undo, a round added),
// and its result, changed by hand (endGameSession with the result; the match
// keeps its day). The match in play is scored on the page itself, so this
// sheet opens on a finished one; on the live match it shows the same card.
import { useEffect, useRef, useState } from 'react'
import { Button, ChipRadioGroup, ResponsiveSheet } from '../../../ui'
import { useGameMatch } from '../../../hooks/useGameMatch.js'
import { resultModeOf } from '../../../utils/game.js'
import { longDay } from '../../../utils/trackerPageLog.js'
import { RESULTS, matchHead } from '../../../utils/gameScorecard.js'
import { colorOf } from '../TrackerIcon.jsx'
import Scorecard from './Scorecard.jsx'
import g from './Game.module.css'

export default function MatchSheet({ tracker, rkey, onClose }) {
  const match = useGameMatch(tracker)
  const found = rkey ? match.entries.find((e) => e.rkey === rkey) || null : null
  // The sheet keeps drawing the match while it closes.
  const lastRef = useRef(null)
  if (found) lastRef.current = found
  const session = found || lastRef.current
  const [result, setResult] = useState(session?.value?.result || '')
  const open = !!rkey && !!found
  const stored = session?.value?.result || ''
  const canPick = resultModeOf(tracker) !== 'none' || !!stored
  const finished = !!(session?.value?.endedAt || session?.value?.result)

  // Re-read the stored result whenever the sheet opens on a match.
  useEffect(() => {
    if (rkey) setResult(session?.value?.result || '')
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [rkey])

  const saveResult = async () => {
    if (!session || !result || result === stored) return
    await match.end(session, result)
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={session ? `${matchHead(tracker, session)}, ${longDay(session.value?.date)}` : 'Match'}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Close
          </Button>
          {finished && canPick && (
            <Button variant="label" color={colorOf(tracker)} full disabled={!result || result === stored} busy={match.busy} busyLabel="Saving" onClick={saveResult}>
              Save the result
            </Button>
          )}
        </>
      }
    >
      {session && (
        <div className={g.sheetBody}>
          <Scorecard tracker={tracker} session={session} match={match} />
          {finished && canPick && (
            <ChipRadioGroup legend="The result" value={result} onChange={setResult} options={RESULTS.map((r) => ({ value: r.value, label: r.label }))} />
          )}
        </div>
      )}
    </ResponsiveSheet>
  )
}
