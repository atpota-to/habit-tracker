// A game tracker's page parts (P6.6; data-map §6.6):
//
//   GameTop    under the head: the match in play, its scorecard (rounds,
//              the next round's form or the cricket grid), with Discard;
//              the screen stays awake while it is up (useWakeLock).
//   GameParts  after the rows: the record over finished matches (played,
//              won-lost-drew, the share won, the best) and head to head.
//
// The foot (GameFoot) starts a match, or ends the one in play.
import { Button, Icons, List, ListRow, Section } from '../../../ui'
import { useGameMatch } from '../../../hooks/useGameMatch.js'
import { useWakeLock } from '../../../hooks/useWakeLock.js'
import { hhmm } from '../../../utils/dates.js'
import { headToHeadRows, matchHead, matchTotals, recordRows } from '../../../utils/gameScorecard.js'
import Scorecard from './Scorecard.jsx'
import g from './Game.module.css'

export function GameTop({ tracker, headingLevel = 2, compact = false }) {
  const match = useGameMatch(tracker)
  const live = match.live
  const archived = !!tracker.value?.archivedAt
  // Keep the screen on while a match is being scored (the scorecard, data-map §6.6).
  useWakeLock(!!live && !compact && !archived)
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
        archived ? undefined : (
          <Button variant="text" size="sm" icon={<Icons.close size={16} />} onClick={() => match.discard(live)} aria-label="Discard this match">
            Discard
          </Button>
        )
      }
    >
      <Scorecard tracker={tracker} session={live} match={match} editable={!archived} />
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
