// A game tracker's foot (P6.6): with no match in play, "Log a past one" (the
// log sheet, a finished match in one go: logGameSession) and "Start a match"
// (who you are playing, then startGameSession); with one in play, its end:
// "End: won" when the scores decide it, "End the match" otherwise, or, when
// you pick the result yourself, a sheet that asks how it ended.
import { useRef, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, Field, PickGroup, ResponsiveSheet } from '../../../ui'
import { openLogSheet } from '../../../app/overlays.js'
import { useGameMatch } from '../../../hooks/useGameMatch.js'
import { derivedResult, endButton, resultModeOf } from '../../../utils/game.js'
import { RESULTS, isVersus, matchTotals, oppName, recentOpponents } from '../../../utils/gameScorecard.js'
import { colorOf } from '../TrackerIcon.jsx'
import g from './Game.module.css'

// Long enough for a sheet to close and hand focus back before it moves on.
const AFTER_SHEET_MS = 320

function StartSheet({ open, onClose, tracker, entries, onStart, busy }) {
  const [who, setWho] = useState('')
  const fieldRef = useRef(null)
  const recent = recentOpponents(entries, 4)
  const go = () => onStart(who.trim())
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Start a match"
      initialFocus={fieldRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="label" color={colorOf(tracker)} full busy={busy} busyLabel="Starting" onClick={go}>
            Start
          </Button>
        </>
      }
    >
      <div className={g.sheetBody}>
        <Field
          ref={fieldRef}
          label="Who are you playing?"
          note="optional"
          value={who}
          maxLength={64}
          autoComplete="off"
          placeholder={recent[0] || 'A name'}
          onChange={(e) => setWho(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault()
              go()
            }
          }}
        />
        {recent.length > 0 && (
          <PickGroup label="Played before" options={recent.map((o) => ({ value: o, label: o }))} value={recent.find((o) => o === who.trim()) ?? null} onChange={setWho} color={colorOf(tracker)} />
        )}
      </div>
    </ResponsiveSheet>
  )
}

function EndSheet({ open, onClose, tracker, session, onEnd, busy }) {
  const [result, setResult] = useState(null)
  const line = matchTotals(tracker, session).line
  const opp = String(session?.value?.opponent || '').trim()
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="How did it end?"
      description={[line, opp ? `against ${opp}` : ''].filter(Boolean).join(' ') || undefined}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="label" color={colorOf(tracker)} full disabled={!result} busy={busy} busyLabel="Ending" onClick={() => result && onEnd(result)}>
            End the match
          </Button>
        </>
      }
    >
      <ChoiceGroup legend="The result" hideLegend value={result} onChange={setResult}>
        {RESULTS.map((r) => (
          <ChoiceCard key={r.value} value={r.value} title={r.label} />
        ))}
      </ChoiceGroup>
    </ResponsiveSheet>
  )
}

export default function GameFoot({ tracker, size = 'lg', className }) {
  const match = useGameMatch(tracker)
  const [sheet, setSheet] = useState(null) // 'start' | 'end'
  const live = match.live
  const color = colorOf(tracker)
  const name = tracker.value?.name || 'the game'
  const mode = resultModeOf(tracker)

  const start = async (opponent) => {
    const res = await match.start(opponent)
    if (res?.ok) {
      setSheet(null)
      // The new match's first round is the next thing to do.
      setTimeout(() => document.querySelector('[data-round-form] input, [data-round-form] select, [data-cricket-board] [role="radio"][tabindex="0"]')?.focus(), AFTER_SHEET_MS)
    }
  }
  const end = async (result) => {
    const res = await match.end(live, result)
    if (res?.ok) setSheet(null)
  }

  let body
  if (live) {
    const btn = endButton(mode, null, derivedResult(tracker, live))
    const manual = mode === 'manual'
    body = (
      <Button variant="label" color={color} size={size} full busy={match.busy && sheet !== 'end'} busyLabel="Ending" onClick={() => (manual ? setSheet('end') : end(undefined))}>
        {manual ? 'End the match' : btn.label}
      </Button>
    )
  } else {
    body = (
      <>
        <Button variant="secondary" size={size} onClick={() => openLogSheet(tracker.uri)} aria-label={`Log a match of ${name} you played`}>
          Log a past one
        </Button>
        <Button variant="label" color={color} size={size} full busy={match.busy && !sheet} busyLabel="Starting" onClick={() => (isVersus(tracker) ? setSheet('start') : start(''))}>
          Start a match
        </Button>
      </>
    )
  }

  return (
    <div className={[g.foot, className].filter(Boolean).join(' ')} data-label={color}>
      {body}
      <StartSheet open={sheet === 'start'} onClose={() => setSheet(null)} tracker={tracker} entries={match.entries} onStart={start} busy={match.busy} />
      {live && <EndSheet open={sheet === 'end'} onClose={() => setSheet(null)} tracker={tracker} session={live} onEnd={end} busy={match.busy} />}
      <span className="sr" aria-live="polite">
        {live ? `A match ${oppName(live) === 'Them' ? '' : `against ${oppName(live)} `}is in play.` : ''}
      </span>
    </div>
  )
}
