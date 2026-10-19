// "Groups and challenges" on Friends: the phone's carousel of cards (D11)
// and the desktop rail's card of rows plus a featured challenge (DD5). The
// list comes from hooks/useFriendsGroups; each challenge reads your own
// standing (`challengeSelfProgress`), and one in a group space its members'
// standings too (hooks/useSpaceLeaderboard, which works without the
// AppView), so it can print your rank: "3rd of 6", a rank, never a name.
// A public challenge's cross-user standings have no reader yet, so its card
// shows your own figure.
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, Icons, List, ListRow, PrivacyNote, RowIcon } from '../../ui'
import { GROUPS_PATH, NEW_CHALLENGE_PATH, challengePath } from '../../app/nav.js'
import { challengeSelfProgress, trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useSpaceLeaderboard } from '../../hooks/useSpaceLeaderboard.js'
import { labelOf } from '../../utils/labels.js'
import { rankParticipants } from '../../utils/challenge.js'
import { challengeFigure, featuredKicker, membersText, rankOf } from '../../utils/friendsGroups.js'
import s from './Friends.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

/** A challenge's colour: the tracker you count it with, else grey. */
function colorOf(entry) {
  const t = entry?.participation ? trackerByUri(entry.participation.value?.tracker) : null
  return labelOf(t) || 'grey'
}

/** Your standing in one challenge, as the figure its card prints. */
function useFigure(entry) {
  useTrackers() // re-read the standing whenever the store changes
  const status = entry.joined ? challengeSelfProgress(entry.challenge) : null
  const board = useSpaceLeaderboard(entry.space && entry.joined ? entry.challenge : null)
  const mine = entry.participation?.value?.tracker
  const rank = entry.space && entry.joined ? rankOf(rankParticipants(board.rows || []).map((r) => ({ ...r, you: r.trackerUri === mine }))) : null
  return challengeFigure(entry, status, rank)
}

function ChallengeTile({ entry }) {
  const fig = useFigure(entry)
  const color = colorOf(entry)
  const kicker = [entry.space ? 'Group' : entry.kind, entry.when].filter(Boolean).join(' · ')
  return (
    <li className={s.gcItem}>
      {/* No data-surface here: the card is the link, and its focus ring sits
          on the page around it, so it keeps the page's ink ring. */}
      <Link to={challengePath(entry.uri)} className={s.gcCard} data-tone="solid" data-label={color}>
        <span className={s.gcKicker}>{kicker}</span>
        <span className={s.gcName}>{entry.name}</span>
        {fig && (
          <span className={s.gcFigure}>
            {fig.big} {fig.small && <span className={s.gcSmall}>{fig.small}</span>}
          </span>
        )}
      </Link>
    </li>
  )
}

function GroupTile({ group }) {
  const members = membersText(group.members)
  return (
    <li className={s.gcItem}>
      <Link to={GROUPS_PATH} className={s.gcCard} data-tone="neutral">
        <span className={cx(s.gcKicker, s.gcKickerLock)}>
          <Icons.lock size={12} strokeWidth={2.6} />
          Private group
        </span>
        <span className={s.gcName}>{group.name}</span>
        {members && <span className={s.gcMembers}>{members}</span>}
      </Link>
    </li>
  )
}

/** The one space sentence, when a private group or its standings are shown (spec §7, D-8). */
function SpaceNote({ entries, groups, className }) {
  if (!groups.length && !entries.some((e) => e.space)) return null
  return (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={className}>
      Private groups and their standings are in a private space.
    </PrivacyNote>
  )
}

/** D11: the swipeable row of cards, with See all. */
export function GroupsCarousel({ entries, groups }) {
  const titleId = useId()
  const empty = !entries.length && !groups.length
  return (
    <section aria-labelledby={titleId} className={s.gc}>
      <div className={s.gcHead}>
        <h2 id={titleId} className={s.sectionTitle}>
          Groups and challenges
        </h2>
        <Link to={GROUPS_PATH} className={s.seeAll}>
          See all<span className="sr">, groups and challenges</span>
        </Link>
      </div>
      {empty ? (
        <div className={s.gcEmpty}>
          <ListRow as="div" variant="card" title="Start a challenge" subtitle="Run it with friends, in public or in a private group" href={NEW_CHALLENGE_PATH} linkAs={Link} />
        </div>
      ) : (
        <ul role="list" className={s.gcRow}>
          {entries.map((e) => (
            <ChallengeTile key={e.uri} entry={e} />
          ))}
          {groups.map((g) => (
            <GroupTile key={g.uri} group={g} />
          ))}
        </ul>
      )}
      <SpaceNote entries={entries} groups={groups} className={s.spaceNote} />
    </section>
  )
}

function ChallengeRow({ entry }) {
  const fig = useFigure(entry)
  const color = colorOf(entry)
  return (
    <ListRow
      title={entry.name}
      subtitle={[entry.space ? 'Group challenge' : '', entry.when].filter(Boolean).join(' · ') || undefined}
      leading={<RowIcon size={32} color={color} icon={<Icons.trophy size={18} />} />}
      value={
        fig ? (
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
export function GroupsCard({ entries, groups }) {
  const empty = !entries.length && !groups.length
  return (
    <Card title="Groups and challenges" pad="list" action={{ label: 'See all', href: GROUPS_PATH, linkAs: Link }}>
      {empty ? (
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
              key={g.uri}
              title={g.name}
              subtitle="Private group"
              leading={<RowIcon size={32} tone="neutral" icon={<Icons.lock size={16} />} />}
              value={membersText(g.members) || undefined}
              href={GROUPS_PATH}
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

/** DD5: the next challenge you haven't joined, on its colour, with Join. */
export function FeaturedChallenge({ entry }) {
  const titleId = useId()
  if (!entry) return null
  const v = entry.challenge.value || {}
  const color = colorOf(entry)
  return (
    <Card tone="tint" color={color} as="section" aria-labelledby={titleId} className={s.featured}>
      <p className={s.featuredKicker}>{featuredKicker(entry)}</p>
      <h2 id={titleId} className={s.featuredName}>
        {entry.name}
      </h2>
      {v.description && <p className={s.featuredLine}>{v.description}</p>}
      <Button variant="label" color={color} size="sm" href={challengePath(entry.uri)} linkAs={Link} className={s.featuredJoin}>
        Join
      </Button>
    </Card>
  )
}

