// A game tracker's foot (P6.6): with no match in play, "Log a past one" (the
// log sheet, a finished match in one go: logGameSession) and "Start a match"
// (who you are playing, then startGameSession); with one in play, its end:
// "End as a win" when the scores decide it, "End the match" otherwise, or,
// when you pick the result yourself, a sheet that asks how it ended. Ending
// a match takes its button away, so focus goes to "Start a match".
//
// WhoSheet, the "who are you playing" sheet, also changes the opponent of
// the match in play (GameParts) and is reused there.
import { useEffect, useId, useRef, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, Field, FieldLabel, Pick, PickGroup, PrivacyNote, ResponsiveSheet } from '../../../ui'
import { openLogSheet } from '../../../app/overlays.js'
import { useGameMatch } from '../../../hooks/useGameMatch.js'
import { SPACE_COPY } from '../../../constants/spaces.js'
import { isTouchDevice } from '../../../utils/device.js'
import { derivedResult, endButton, resultModeOf } from '../../../utils/game.js'
import { RESULTS, isVersus, matchTotals, oppName, recentOpponents } from '../../../utils/gameScorecard.js'
import { privacyFor } from '../../../utils/trackerPageLog.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import g from './Game.module.css'

// Long enough for a sheet to close and hand focus back before it moves on.
const AFTER_SHEET_MS = 320

/** After the button that held focus goes (an end, a discard): the foot's new primary. */
export function focusGameFoot(delay = 0) {
  const go = () => {
    const next = document.querySelector('main [data-game-foot] [data-primary]')
    if (next) next.focus()
    else document.getElementById('main')?.focus({ preventScroll: true })
  }
  if (delay) setTimeout(go, delay)
  else requestAnimationFrame(go)
}

/**
 * Who a match is against: the field, the names played before, and who will
 * see the name (it goes into the match, which takes the tracker's
 * visibility). `onSave(name)` with the trimmed name.
 */
export function WhoSheet({ open, onClose, tracker, entries, onSave, busy, title = 'Start a match', submitLabel = 'Start', busyLabel = 'Starting', initial = '' }) {
  const [who, setWho] = useState(initial)
  const [touch] = useState(() => isTouchDevice())
  const fieldRef = useRef(null)
  const pickedId = useId()
  const privacyId = useId()
  const recent = recentOpponents(entries, 4)
  const pv = privacyFor(tracker, 'match')
  useEffect(() => {
    if (open) setWho(initial || '')
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])
  const go = () => onSave(who.trim())
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={title}
      // On a touch screen focus goes to the sheet, not the field (a field
      // focused on open is blurred there, which would drop focus out of it).
      initialFocus={touch ? undefined : fieldRef}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button variant="label" color={colorIdOf(tracker)} full busy={busy} busyLabel={busyLabel} onClick={go}>
            {submitLabel}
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
          aria-describedby={privacyId}
          onChange={(e) => setWho(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault()
              go()
            }
          }}
        />
        {recent.length > 0 && (
          <div className={g.picked}>
            <FieldLabel id={pickedId}>Played before</FieldLabel>
            <PickGroup labelledBy={pickedId} options={recent.map((o) => ({ value: o, label: o }))} value={recent.find((o) => o === who.trim()) ?? null} onChange={setWho} color={colorIdOf(tracker)} />
          </div>
        )}
        <PrivacyNote id={privacyId} kind={pv.kind} notEncrypted={pv.kind === 'space' ? SPACE_COPY.notEncrypted : undefined}>
          {pv.text}
        </PrivacyNote>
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
          <Button variant="label" color={colorIdOf(tracker)} full disabled={!result} busy={busy} busyLabel="Ending" onClick={() => result && onEnd(result)}>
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
  const color = colorIdOf(tracker)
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
    const fromSheet = sheet === 'end'
    const res = await match.end(live, result)
    if (res?.ok) {
      setSheet(null)
      // The end button goes with the match: "Start a match" is what is left.
      focusGameFoot(fromSheet ? AFTER_SHEET_MS : 0)
    }
  }

  const onStart = () => {
    if (!isVersus(tracker)) return start('')
    // A match discarded just now: its Undo goes, not over the sheet.
    match.dropDiscardUndo()
    setSheet('start')
  }

  let body
  if (live) {
    const btn = endButton(mode, null, derivedResult(tracker, live))
    const manual = mode === 'manual'
    body = (
      <Button variant="label" color={color} size={size} full busy={match.busy && sheet !== 'end'} busyLabel="Ending" data-primary="" onClick={() => (manual ? setSheet('end') : end(undefined))}>
        {manual ? 'End the match' : btn.label}
      </Button>
    )
  } else {
    body = (
      <>
        <Pick color={color} size={size === 'lg' ? 'lg' : 'md'} onClick={() => openLogSheet(tracker.uri)} aria-label={`Log a past one: a match of ${name}`}>
          Log a past one
        </Pick>
        <Button variant="label" color={color} size={size} full busy={match.busy && !sheet} busyLabel="Starting" data-primary="" onClick={onStart}>
          Start a match
        </Button>
      </>
    )
  }

  return (
    <div className={[g.foot, className].filter(Boolean).join(' ')} data-label={color} data-game-foot="">
      {body}
      <WhoSheet open={sheet === 'start'} onClose={() => setSheet(null)} tracker={tracker} entries={match.entries} onSave={start} busy={match.busy} />
      {live && <EndSheet open={sheet === 'end'} onClose={() => setSheet(null)} tracker={tracker} session={live} onEnd={end} busy={match.busy} />}
      <span className="sr" aria-live="polite">
        {live ? `A match ${oppName(live) === 'Them' ? '' : `against ${oppName(live)} `}is in play.` : ''}
      </span>
    </div>
  )
}
