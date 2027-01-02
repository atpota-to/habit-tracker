// A challenge as a row (D12): Groups and challenges' own, an area's page
// (screens/area/), and the community challenges that are over
// (screens/community/, D-81).
import { Link } from 'react-router-dom'
import { Icons, ListRow, RowIcon, Skeleton } from '../../ui'
import { challengePath } from '../../app/nav.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { spaceOf, useTrackers } from '../../state/trackerStore.js'
import { challengeColor, colorTrackerFor, phaseOf, standingFor } from '../../utils/groups.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import ChallengeLine from './ChallengeLine.jsx'

/**
 * A challenge as a row: its name, its line and your standing on the right.
 * `compact`: drawn to ui/TrackerRow's measure (a 36px tile, its name's
 * weight, 58px), for a row among an area's trackers (screens/area/).
 * `offered`: the list holds ones that were never yours to be in, so one that
 * is over says nothing of not having joined it. `from`: as CommunityCard's.
 */
export function ChallengeRow({ item, now, myDid, compact = false, offered = false, from }) {
  const { challenge, tracker, participation } = item
  const v = challenge.value || {}
  // The same board the challenge's page draws, so the row and the hero agree ("3rd of 6").
  const board = useChallengeBoard(challenge, { myDid, joined: !!participation, active: !!participation, now })
  const standing = participation
    ? standingFor({ v, status: board.status, board: board.ranked.length > 1 ? board.ranked : null })
    : null
  const past = offered && !participation && phaseOf(v, now) === 'ended'
  const { trackers } = useTrackers()
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  return (
    <ListRow
      title={v.name || 'Challenge'}
      subtitle={<ChallengeLine value={v} now={now} />}
      leading={<RowIcon color={color} size={compact ? 36 : 40} icon={<ChallengeIcon challenge={challenge} tracker={tracker} />} />}
      density={compact ? 'tracker' : undefined}
      value={
        // The board is still being read: no figure yet, rather than your own
        // that turns into a rank a moment later.
        participation && board.loading ? (
          <Skeleton width={56} height={14} />
        ) : standing ? (
          <>
            <strong>{standing.strong}</strong> {standing.rest}
          </>
        ) : participation || past ? undefined : (
          'Not joined'
        )
      }
      chevron={!standing && (past || (!!participation && !board.loading))}
      href={challengePath(challenge.uri)}
      linkAs={Link}
      state={from ? { from } : undefined}
    />
  )
}

// A challenge you joined whose record isn't here: gone (open it to take it
// off your list), hidden by a moderator (D-66: nothing of it is drawn, its
// name neither), or not reachable just now (open it to try again).
// `compact` as ChallengeRow's.
export function UnreadRow({ item, online, compact = false }) {
  const gone = item.state === 'missing'
  const down = item.state === 'down'
  return (
    <ListRow
      title={down ? 'A challenge that isn’t shown' : gone ? 'A challenge that’s gone' : 'A challenge you joined'}
      subtitle={
        down
          ? 'It was hidden by a moderator. Open it to take it off your list.'
          : gone
            ? 'It was deleted. Open it to take it off your list.'
            : online
              ? 'Its host didn’t answer. Open it to try again or remove it.'
              : 'It needs a connection to load. Open it to remove it.'
      }
      leading={<RowIcon tone="neutral" size={compact ? 36 : 40} icon={<Icons.trophy size={20} />} />}
      density={compact ? 'tracker' : undefined}
      href={challengePath(item.uri)}
      linkAs={Link}
    />
  )
}
