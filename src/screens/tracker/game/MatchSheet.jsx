// A finished match, corrected (P6.6; History's Edit on a game, data-map
// §2.3): its scorecard (rounds edited or deleted with Undo, a round added),
// who it was against, and its result, changed by hand. Rounds are written at
// once; who and the result wait for Save. A correction is not a new match:
// the result goes through setGameResult (the match keeps its end and its day,
// and nothing is shared to Bluesky), the name through setGameOpponent. When
// the scores decide the result, the store works it out again as rounds
// change; when you pick it, it stays as picked, and the sheet says so. The
// match in play is scored on the page itself; opened on it, this sheet shows
// the same card and who it is against.
import { useEffect, useId, useRef, useState } from 'react'
import { Button, ChipRadioGroup, Field, PrivacyNote, ResponsiveSheet } from '../../../ui'
import { useGameMatch } from '../../../hooks/useGameMatch.js'
import { SPACE_COPY } from '../../../constants/spaces.js'
import { resultModeOf } from '../../../utils/game.js'
import { longDay, privacyFor } from '../../../utils/trackerPageLog.js'
import { RESULTS, followStored, isVersus, matchHead } from '../../../utils/gameScorecard.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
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
  const [who, setWho] = useState(String(session?.value?.opponent || ''))
  const privacyId = useId()
  const open = !!rkey && !!found
  const stored = session?.value?.result || ''
  const storedWho = String(session?.value?.opponent || '').trim()
  const mode = resultModeOf(tracker)
  const canPick = mode !== 'none' || !!stored
  const finished = !!(session?.value?.endedAt || session?.value?.result)
  const versus = isVersus(tracker)
  const pickResult = finished && canPick
  const resultChanged = pickResult && !!result && result !== stored
  const whoChanged = versus && who.trim() !== storedWho
  const pv = privacyFor(tracker, 'match')

  // Read the stored result and name when the sheet opens on a match, and
  // follow them after that until you change yours.
  const storedName = String(session?.value?.opponent || '')
  const seen = useRef({ rkey: null, result: '', who: '' })
  useEffect(() => {
    const was = seen.current
    seen.current = { rkey, result: stored, who: storedName }
    if (!rkey) return
    const opened = was.rkey !== rkey
    setResult((shown) => (opened ? stored : followStored(shown, was.result, stored)))
    setWho((shown) => (opened ? storedName : followStored(shown, was.who, storedName)))
  }, [rkey, stored, storedName])

  const save = async () => {
    if (!session || (!resultChanged && !whoChanged)) return
    if (whoChanged) {
      const res = await match.setOpponent(session, who)
      if (res?.ok === false) return
    }
    if (resultChanged) await match.setResult(session, result)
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
          {(pickResult || versus) && (
            <Button variant="label" color={colorIdOf(tracker)} full disabled={!resultChanged && !whoChanged} busy={match.busy} busyLabel="Saving" onClick={save}>
              Save changes
            </Button>
          )}
        </>
      }
    >
      {session && (
        <div className={g.sheetBody}>
          <Scorecard tracker={tracker} session={session} match={match} />
          {versus && (
            <Field
              label="Against"
              note="optional"
              value={who}
              maxLength={64}
              autoComplete="off"
              aria-describedby={privacyId}
              onChange={(e) => setWho(e.target.value)}
            />
          )}
          {pickResult && (
            <ChipRadioGroup legend="The result" value={result} onChange={setResult} options={RESULTS.map((r) => ({ value: r.value, label: r.label }))} />
          )}
          {/* A picked result is the one thing a round correction can't change (the scores decide the others). */}
          {pickResult && mode === 'manual' && <p className={g.note}>Changing a round leaves the result as you picked it.</p>}
          {versus && (
            <PrivacyNote id={privacyId} kind={pv.kind} notEncrypted={pv.kind === 'space' ? SPACE_COPY.notEncrypted : undefined}>
              {pv.text}
            </PrivacyNote>
          )}
        </div>
      )}
    </ResponsiveSheet>
  )
}
