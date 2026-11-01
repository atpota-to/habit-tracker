// A game tracker's page parts (P6.6; data-map §6.6):
//
//   GameTop    under the head: the match in play, its scorecard (rounds,
//              the next round's form or the cricket grid), with Discard;
//              the screen stays awake while it is up (useWakeLock). Read
//              only when archived or its group is closed to you.
//   GameParts  after the rows: the record over finished matches (played,
//              won-lost-drew, the share won, the best) and head to head.
//
// The foot (GameFoot) starts a match, or ends the one in play.
import { useState } from 'react'
import { Button, Icons, List, ListRow, Section } from '../../../ui'
import { useGameMatch } from '../../../hooks/useGameMatch.js'
import { useWakeLock } from '../../../hooks/useWakeLock.js'
import { hhmm } from '../../../utils/dates.js'
import { headToHeadRows, matchHead, matchTotals, recordRows } from '../../../utils/gameScorecard.js'
import { isVersus } from '../../../utils/gameScorecard.js'
import { closedLockOf } from '../../../utils/spacesView.js'
import Scorecard from './Scorecard.jsx'
import { WhoSheet, focusGameFoot } from './GameFoot.jsx'
import g from './Game.module.css'

export function GameTop({ tracker, headingLevel = 2, compact = false }) {
  const match = useGameMatch(tracker)
  const live = match.live
  // Archived, or its group closed to you (the foot's line says why): the
  // match only reads, as History does there. Nothing is scored, changed or
  // discarded from here.
  const readOnly = !!tracker.value?.archivedAt || !!closedLockOf(tracker)
  const [who, setWho] = useState(false)
  // Keep the screen on while a match is being scored (the scorecard, data-map §6.6).
  useWakeLock(!!live && !compact && !readOnly)
  if (!live) return null
  const head = matchHead(tracker, live)
  const since = hhmm(live.value?.startedAt)
  if (compact) {
    const line = matchTotals(tracker, live).line
    return (
      <Section title="Match in play" headingLevel={headingLevel}>
        <p className={g.compactLine}>{[head, line, since ? `since ${since}` : ''].filter(Boolean).join(' · ')}</p>
      </Section>
    )
  }
  return (
    <Section
      title="Match in play"
      meta={[head, since ? `since ${since}` : ''].filter(Boolean).join(' · ')}
      headingLevel={headingLevel}
      action={
        readOnly ? undefined : (
          <span className={g.headActions}>
            {isVersus(tracker) && (
              <Button variant="text" size="sm" onClick={() => setWho(true)} aria-label="Change who you are playing">
                Change
              </Button>
            )}
            <Button
              variant="text"
              size="sm"
              icon={<Icons.close size={16} />}
              onClick={async () => {
                const res = await match.discard(live)
                // Discard goes with the match: "Start a match" in the foot is what is left.
                if (res?.ok) focusGameFoot()
              }}
              aria-label="Discard this match"
            >
              Discard
            </Button>
          </span>
        )
      }
    >
      <Scorecard tracker={tracker} session={live} match={match} editable={!readOnly} />
      {isVersus(tracker) && !readOnly && (
        <WhoSheet
          open={who}
          onClose={() => setWho(false)}
          tracker={tracker}
          entries={match.entries}
          title="Change who you're playing"
          submitLabel="Save"
          busyLabel="Saving"
          initial={String(live.value?.opponent || '')}
          busy={match.busy}
          onSave={async (name) => {
            const res = await match.setOpponent(live, name)
            if (res?.ok) setWho(false)
          }}
        />
      )}
    </Section>
  )
}

export default function GameParts({ tracker, entries, headingLevel = 2, compact = false }) {
  const rows = recordRows(tracker, entries)
  const h2h = compact ? [] : headToHeadRows(tracker, entries)
  if (!rows.length) {
    return compact ? null : (
      <Section title="Record" headingLevel={headingLevel}>
        <p className={g.note}>No finished matches yet. Start one, or log one you played.</p>
      </Section>
    )
  }
  return (
    <>
      <Section title="Record" headingLevel={headingLevel}>
        <List label="The record so far">
          {rows.map((x) => (
            <ListRow key={x.label} size="sm" title={x.label} value={x.value} />
          ))}
        </List>
      </Section>
      {h2h.length > 0 && (
        <Section title="Head to head" headingLevel={headingLevel}>
          <List label="Head to head, won and lost">
            {h2h.map((x) => (
              <ListRow key={x.label} size="sm" title={x.label} subtitle={`${x.games} ${x.games === 1 ? 'match' : 'matches'}`} value={x.value} />
            ))}
          </List>
        </Section>
      )}
    </>
  )
}
