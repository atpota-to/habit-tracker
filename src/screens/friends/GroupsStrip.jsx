// "Groups and challenges" on Friends: the phone's carousel of cards (D11)
// and the desktop rail's card of rows plus a featured challenge (DD5). The
// list comes from hooks/useFriendsGroups; each challenge reads the same board
// and standing as its Groups row and its page (hooks/useChallengeBoard,
// utils/groups.js#standingFor): a group's members' board (works without the
// AppView) or a public challenge's AppView board, so it can print your rank,
// "3rd of 6", a rank, never a name; with no board, your own figure
// ("12 days in a row", "47.6 km"). A community challenge you aren't in (D-81)
// is the rail's featured one, and a phone's first tile. A challenge wears the colour every surface
// gives it (utils/groups.js#challengeColor: its own, its template's, then
// the tracker you count it with), and its icon the counted tracker's glyph
// when it is a streak (ChallengeIcon).
//
// With none to show, each says "Start a challenge" only once the store has
// loaded your own (`own`, hooks/useOwnRecords): until then a row's shape,
// and after a failed load that it couldn't load them, with Try again
// (groups/OwnUnknown.jsx).
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, Icons, List, ListRow, PrivacyNote, RowIcon, Skeleton } from '../../ui'
import { useScrollEdges } from '../../ui/scrollEdges.js'
import { GROUPS_PATH, NEW_CHALLENGE_PATH, challengePath, groupPagePath } from '../../app/nav.js'
import { spaceOf, trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { useSharedTotal } from '../../hooks/useSharedTotal.js'
import { challengeColor, colorTrackerFor, standingFor } from '../../utils/groups.js'
import { COMMUNITY_COPY } from '../../utils/communityView.js'
import { featuredKicker, featuredLine, membersText } from '../../utils/friendsGroups.js'
import { kindTitle } from '../../utils/groupKind.js'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import OwnUnknown from '../groups/OwnUnknown.jsx'
import SharedTotal from '../shared/SharedTotal.jsx'
import s from './Friends.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

/** A challenge's colour, by the one rule every surface uses (utils/groups.js#challengeColor). */
function useColorOf(entry) {
  const { trackers } = useTrackers()
  const tracker = entry?.participation ? trackerByUri(entry.participation.value?.tracker) : null
  return challengeColor(entry.challenge, colorTrackerFor(entry.challenge, tracker, trackers, spaceOf))
}

/** Your standing in one challenge, as the figure its card prints (the Groups row's rule). */
function useFigure(entry) {
  useTrackers() // re-read the standing whenever the store changes
  const { session } = useAuth()
  const now = useMinute()
  const board = useChallengeBoard(entry.challenge, { myDid: session?.did || null, joined: entry.joined, active: entry.joined, now })
  if (!entry.joined) return null
  // The board is still being read: no figure yet, rather than your own
  // figure that turns into a rank a moment later.
  if (board.loading) return { loading: true }
  const standing = standingFor({ v: entry.challenge.value || {}, status: board.status, board: board.ranked.length > 1 ? board.ranked : null })
  return standing ? { big: standing.strong, small: standing.rest || '' } : null
}

function ChallengeTile({ entry }) {
  const fig = useFigure(entry)
  const color = useColorOf(entry)
  // One offered has no standing: its time goes where the figure would be.
  const offered = entry.community && !entry.joined
  const kicker = [entry.space ? kindTitle(entry.spaceKind) : entry.community ? COMMUNITY_COPY.short : entry.kind, offered ? '' : entry.when].filter(Boolean).join(' · ')
  return (
    <li className={s.gcItem}>
      {/* No data-surface here: the card is the link, and its focus ring sits
          on the page around it, so it keeps the page's ink ring. */}
      <Link to={challengePath(entry.uri)} className={s.gcCard} data-tone="solid" data-label={color}>
        <span className={s.gcKicker}>{kicker}</span>
        <span className={s.gcName}>{entry.name}</span>
        {offered && entry.when && <span className={s.gcWhen}>{entry.when}</span>}
        {fig?.loading ? (
          <span className={s.gcFigure} aria-hidden="true">
            <Skeleton width={72} height={28} radius={8} />
          </span>
        ) : (
          fig && (
            <span className={s.gcFigure}>
              {fig.big} {fig.small && <span className={s.gcSmall}>{fig.small}</span>}
            </span>
          )
        )}
      </Link>
    </li>
  )
}

function GroupTile({ group }) {
  const members = membersText(group.members)
  return (
    <li className={s.gcItem}>
      <Link to={groupPagePath(group.key)} className={s.gcCard} data-tone="neutral">
        <span className={cx(s.gcKicker, s.gcKickerLock)}>
          {group.kind === 'group' ? <Icons.people size={12} strokeWidth={2.6} /> : <Icons.lock size={12} strokeWidth={2.6} />}
          {kindTitle(group.kind)}
        </span>
        <span className={s.gcName}>{group.name}</span>
        {members && <span className={s.gcMembers}>{members}</span>}
      </Link>
    </li>
  )
}

/** The one space sentence, when a group, a circle or its standings are shown (spec §7, D-8). */
function SpaceNote({ entries, groups, className }) {
  const kinds = new Set([...groups.map((g) => g.kind), ...entries.map((e) => e.spaceKind)])
  const both = kinds.has('group') && kinds.has('circle')
  if (!kinds.has('group') && !kinds.has('circle')) return null
  return (
    <PrivacyNote kind="space" fold notEncrypted={SPACE_COPY.notEncrypted} className={className}>
      {both ? 'Groups, circles' : kinds.has('group') ? 'Groups' : 'Circles'} and their standings are in a private space.
    </PrivacyNote>
  )
}

/** D11: the swipeable row of cards, with See all. `offer`: a community challenge you aren't in, its first card. */
export function GroupsCarousel({ entries: yours, offer = null, groups, own = 'known' }) {
  const titleId = useId()
  const entries = offer ? [offer, ...yours.filter((e) => e.uri !== offer.uri)] : yours
  // Each side fades while more cards are hidden there (base.css).
  const rowEdges = useScrollEdges('x')
  const empty = !entries.length && !groups.length
  return (
    <section aria-labelledby={titleId} className={s.gc}>
      <div className={s.gcHead}>
        <h2 id={titleId} className={s.sectionTitle}>
          Groups and challenges
        </h2>
        {/* Read "See all groups and challenges": the hidden words start with their own space. */}
        <Link to={GROUPS_PATH} className={s.seeAll}>
          See all<span className="sr"> groups and challenges</span>
        </Link>
      </div>
      {empty && own !== 'known' ? (
        <div className={s.gcEmpty}>
          <OwnUnknown own={own} className={s.gcUnknown} />
        </div>
      ) : empty ? (
        <div className={s.gcEmpty}>
          <ListRow as="div" variant="card" title="Start a challenge" subtitle="Run it with friends, in public or in a circle" href={NEW_CHALLENGE_PATH} linkAs={Link} />
        </div>
      ) : (
        <ul ref={rowEdges} role="list" className={s.gcRow}>
          {entries.map((e) => (
            <ChallengeTile key={e.uri} entry={e} />
          ))}
          {groups.map((g) => (
            <GroupTile key={g.key} group={g} />
          ))}
        </ul>
      )}
      <SpaceNote entries={entries} groups={groups} className={s.spaceNote} />
    </section>
  )
}

function ChallengeRow({ entry }) {
  const fig = useFigure(entry)
  const color = useColorOf(entry)
  return (
    <ListRow
      title={entry.name}
      // DD5's rows: the name and your standing; one in a group or a circle, or a community one, says so.
      subtitle={entry.space || entry.community ? entry.kind : undefined}
      leading={<RowIcon size={32} color={color} icon={<ChallengeIcon challenge={entry.challenge} tracker={entry.participation ? trackerByUri(entry.participation.value?.tracker) : null} size={18} />} />}
      value={
        fig?.loading ? (
          <Skeleton width={56} height={14} />
        ) : fig ? (
          <>
            <strong>{fig.big}</strong> {fig.compact || fig.small}
          </>
        ) : undefined
      }
      href={challengePath(entry.uri)}
      linkAs={Link}
      chevron={false}
      className={s.railRow}
    />
  )
}

/** DD5: the rail's card, a row per challenge and group. */
export function GroupsCard({ entries, groups, own = 'known' }) {
  const empty = !entries.length && !groups.length
  return (
    <Card title="Groups and challenges" pad="list" action={{ label: 'See all', href: GROUPS_PATH, linkAs: Link }}>
      {empty && own !== 'known' ? (
        <OwnUnknown own={own} className={s.railUnknown} />
      ) : empty ? (
        <p className={s.quiet}>
          No groups or challenges yet.{' '}
          <Link to={NEW_CHALLENGE_PATH} className={s.inlineLink}>
            Start a challenge
          </Link>
        </p>
      ) : (
        <List label="Groups and challenges">
          {entries.map((e) => (
            <ChallengeRow key={e.uri} entry={e} />
          ))}
          {groups.map((g) => (
            <ListRow
              key={g.key}
              title={g.name}
              subtitle={kindTitle(g.kind)}
              leading={<RowIcon size={32} tone="neutral" icon={g.kind === 'group' ? <Icons.people size={16} /> : <Icons.lock size={16} />} />}
              value={membersText(g.members) || undefined}
              href={groupPagePath(g.key)}
              linkAs={Link}
              chevron={false}
              className={s.railRow}
            />
          ))}
        </List>
      )}
      <SpaceNote entries={entries} groups={groups} className={s.spaceNoteRail} />
    </Card>
  )
}

/**
 * DD5: the next challenge you haven't joined (yours, else a public one from
 * the AppView), on its colour, with how many are in and Join, which opens
 * the join sheet on its page (as Starting soon does).
 */
export function FeaturedChallenge({ entry }) {
  const titleId = useId()
  if (!entry) return null
  return <Featured entry={entry} titleId={titleId} />
}

function Featured({ entry, titleId }) {
  const v = entry.challenge.value || {}
  const color = useColorOf(entry)
  const line = featuredLine(entry)
  const now = useMinute()
  const shared = useSharedTotal(entry.challenge, undefined, { now })
  return (
    <Card tone="tint" color={color} as="section" aria-labelledby={titleId} className={s.featured}>
      <p className={s.featuredKicker}>{featuredKicker(entry)}</p>
      <h2 id={titleId} className={s.featuredName}>
        {entry.name}
      </h2>
      {line && <p className={s.featuredLine}>{line}</p>}
      <SharedTotal shared={shared} value={v} color={color} now={now} className={s.featuredShared} />
      <Button variant="label" color={color} size="sm" href={challengePath(entry.uri)} linkAs={Link} state={{ join: true, hint: { value: v } }} className={s.featuredJoin}>
        Join
      </Button>
    </Card>
  )
}

