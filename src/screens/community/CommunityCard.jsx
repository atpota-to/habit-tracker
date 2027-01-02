// A community challenge as a card (D-81; spec §6 "Community challenges", no
// artboard): its colour's tint, its icon, when, its name, the rule, what it is
// about in its maker's words, what everyone has added up where they reach one
// target together, how many are in with someone you follow among
// them, and Join, or where you stand once you are in. The name opens its page;
// Join opens the join sheet there, as Starting soon's cards do. The page and
// Groups and challenges draw the same card.
//
// `from`: the page it is on, where the challenge's way back should say so.
// `own`: hooks/useOwnRecords' word. Until it is 'known' neither Join nor a
// standing is drawn, since which it is isn't. Signed out there is neither.
import { Link } from 'react-router-dom'
import { Button, Icons, Skeleton } from '../../ui'
import { challengePath } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useChallengeBlocks } from '../../hooks/useChallengeBlocks.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { useChallengePeople } from '../../hooks/useChallengePeople.js'
import { useIncluding } from '../../hooks/useIncluding.js'
import { useSharedTotal } from '../../hooks/useSharedTotal.js'
import { spaceOf, trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { COMMUNITY_COPY, cardPeople, cardWords } from '../../utils/communityView.js'
import { challengeColor, colorTrackerFor, hasShared, phaseOf, standingFor } from '../../utils/groups.js'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import SharedTotal from '../shared/SharedTotal.jsx'
import s from './Community.module.css'

/** Your standing, in the words its row in Groups and challenges has; that you are in, before there is one. */
function Standing({ challenge, board, now }) {
  const v = challenge.value
  const running = phaseOf(v, now) !== 'upcoming'
  const standing = running ? standingFor({ v, status: board.status, board: board.ranked.length > 1 ? board.ranked : null }) : null
  if (running && board.loading) return <Skeleton width={72} height={14} />
  return standing ? (
    <p className={s.standing}>
      {/* Under everyone's total, whose figure this is has to be said. */}
      {!hasShared(v) && <span className="sr">You: </span>}
      <strong>{standing.strong}</strong> {[standing.rest, hasShared(v) && 'from you'].filter(Boolean).join(' ')}
    </p>
  ) : (
    <p className={s.in}>
      <Icons.check size={16} />
      You’re in
    </p>
  )
}

export default function CommunityCard({ challenge, now, own, from }) {
  const v = challenge.value
  const { session, isAuthenticated } = useAuth()
  const myDid = (isAuthenticated && session?.did) || null
  const { participations, trackers } = useTrackers()
  const part = (participations || []).find((p) => p.value?.challenge === challenge.uri) || null
  const tracker = part ? trackerByUri(part.value?.tracker) : null
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  const { count } = useChallengePeople(challenge)
  // Nobody is named until who blocked you is known.
  const blocks = useChallengeBlocks(myDid)
  const including = useIncluding(myDid && count > 0 && blocks.known ? challenge.uri : null, { blocked: blocks.blocked })
  const { when, name, rule, about } = cardWords(v, now)
  const people = cardPeople(count, including)
  const known = !!myDid && own === 'known'
  const board = useChallengeBoard(challenge, { myDid, joined: !!part, active: known && !!part, now })
  const shared = useSharedTotal(challenge, board, { now })
  return (
    <li className={s.card} data-label={color}>
      <div className={s.top}>
        <p className={s.when}>{when}</p>
        <ChallengeIcon challenge={challenge} tracker={tracker} size={28} />
      </div>
      <h3 className={s.name}>
        <Link to={challengePath(challenge.uri)} state={from ? { from } : undefined}>{name}</Link>
      </h3>
      <p className={s.rule}>{rule}</p>
      {about && <p className={s.about}>{about}</p>}
      <SharedTotal shared={shared} value={v} color={color} now={now} className={s.shared} />
      {(people || known) && (
        <div className={s.foot}>
          {people && <p className={s.people}>{people}</p>}
          {known &&
            (part ? (
              <Standing challenge={challenge} board={board} now={now} />
            ) : (
              <Button variant="label" color={color} size="sm" href={challengePath(challenge.uri)} linkAs={Link} state={{ join: true, hint: { value: v }, from }} className={s.join}>
                {COMMUNITY_COPY.join}
                <span className="sr"> {name}</span>
              </Button>
            ))}
        </div>
      )}
    </li>
  )
}
