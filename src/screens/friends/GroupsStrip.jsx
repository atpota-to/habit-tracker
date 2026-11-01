// "Groups and challenges" on Friends: the phone's carousel of cards (D11)
// and the desktop rail's card of rows plus a featured challenge (DD5). The
// list comes from hooks/useFriendsGroups; each challenge reads the same board
// and standing as its Groups row and its page (hooks/useChallengeBoard,
// utils/groups.js#standingFor): a group's members' board (works without the
// AppView) or a public challenge's AppView board, so it can print your rank,
// "3rd of 6", a rank, never a name; with no board, your own figure
// ("17 of 18 days", "47.6 km"). A challenge wears the colour every surface
// gives it (utils/groups.js#challengeColor: its own, its template's, then
// the tracker you count it with), and its icon the counted tracker's glyph
// when it is a streak (ChallengeIcon).
//
// Groups of both kinds (decision D-24) show beside the challenges: the ones
// this app made that you're in, and an Open Social group's once it has added
// this app, by its handle (utils/friendsGroups.js#stripGroups,
// #groupTileWords); one closed to you, or not added yet, waits on Groups and
// challenges.
//
// With none to show, each says "Start a challenge" only once the store has
// loaded your own (`own`, hooks/useOwnRecords): until then a row's shape,
// and after a failed load that it couldn't load them, with Try again
// (groups/OwnUnknown.jsx).
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, Icons, List, ListRow, PrivacyNote, RowIcon, Skeleton } from '../../ui'
import { GROUPS_PATH, NEW_CHALLENGE_PATH, challengePath, groupPagePath } from '../../app/nav.js'
import { entriesFor, spaceOf, trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { useSpaces } from '../../state/spaceStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { challengeColor, colorTrackerFor, rankedBoard, standingFor } from '../../utils/groups.js'
import { featuredKicker, featuredLine, groupTileWords, stripGroups } from '../../utils/friendsGroups.js'
import { groupsNoteLead } from '../../utils/spacesView.js'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import OwnUnknown from '../groups/OwnUnknown.jsx'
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
  const { entriesByTracker } = useTrackers() // re-read the standing whenever the store changes
  const { session } = useAuth()
  const now = useMinute()
  const tracker = entry.participation ? trackerByUri(entry.participation.value?.tracker) : null
  const board = useChallengeBoard(entry.challenge, { myDid: session?.did || null, joined: entry.joined, tracker, active: entry.joined, now })
  if (!entry.joined) return null
  // The board is still being read: no figure yet, rather than your own
  // figure that turns into a rank a moment later.
  if (board.loading) return { loading: true }
  const entries = tracker ? entriesByTracker?.[tracker.uri] || entriesFor(tracker.uri) : null
  // A board some members' servers didn't answer for gives your own figure, never a place (rankedBoard).
  const ranked = rankedBoard(board)
  const standing = standingFor({ v: entry.challenge.value || {}, status: board.status, board: ranked.length > 1 ? ranked : null, entries, now })
  return standing ? { big: standing.strong, small: standing.rest || '' } : null
}

function ChallengeTile({ entry }) {
  const fig = useFigure(entry)
  const color = useColorOf(entry)
  const kicker = [entry.space ? 'Group' : entry.kind, entry.when].filter(Boolean).join(' · ')
  return (
    <li className={s.gcItem}>
      {/* No data-surface here: the card is the link, and its focus ring sits
          on the page around it, so it keeps the page's ink ring. */}
      <Link to={challengePath(entry.uri)} className={s.gcCard} data-tone="solid" data-label={color}>
        <span className={s.gcKicker}>{kicker}</span>
        <span className={s.gcName}>{entry.name}</span>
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

/**
 * The groups to show, both kinds (utils/friendsGroups.js#stripGroups: never
 * one closed to you, or a group host's that hasn't added this app), each
 * with what the store says of it that the Friends hook doesn't carry
 * (whether its admins opened it, whether its host still lists you or knows
 * it at all). A group host's group is named by its host (its handle when it
 * has no name), never "A private group": its admins may have opened it.
 */
function useStripGroups(groups) {
  const sp = useSpaces()
  const rows = new Map((sp.groups || []).map((g) => [g.uri, g]))
  const full = (groups || []).map((g) => {
    const r = rows.get(g.uri)
    if (!r) return g
    const name = r.kind === 'hosted' ? sp.labelsBySpace?.[g.uri] || r.name || r.handle || 'A group' : g.name
    return { ...g, name, open: !!r.open, deactivated: !!r.deactivated, vouched: r.vouched ?? null, hostRefused: r.hostRefused || null }
  })
  return stripGroups(full, sp.refusedBySpace)
}

function GroupTile({ group }) {
  const words = groupTileWords(group)
  const Icon = words.open ? Icons.globe : Icons.lock
  return (
    <li className={s.gcItem}>
      <Link to={groupPagePath(group.uri)} className={s.gcCard} data-tone="neutral">
        <span className={cx(s.gcKicker, s.gcKickerLock)}>
          <Icon size={12} strokeWidth={2.6} />
          {words.kicker}
        </span>
        <span className={s.gcName}>{group.name}</span>
        {words.line && <span className={s.gcMembers}>{words.line}</span>}
      </Link>
    </li>
  )
}

/** The one space sentence, when a private group or its standings are shown (spec §7, D-8): its lead for the kinds of group shown. */
function SpaceNote({ entries, groups, className }) {
  if (!groups.length && !entries.some((e) => e.space)) return null
  return (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={className}>
      {groupsNoteLead(groups, { standings: true })}
    </PrivacyNote>
  )
}

/** D11: the swipeable row of cards, with See all. */
export function GroupsCarousel({ entries, groups: all, own = 'known' }) {
  const titleId = useId()
  const groups = useStripGroups(all)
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
  const color = useColorOf(entry)
  return (
    <ListRow
      title={entry.name}
      // DD5's rows: the name and your standing; a group's says it is one.
      subtitle={entry.space ? 'Group challenge' : undefined}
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
export function GroupsCard({ entries, groups: all, own = 'known' }) {
  const groups = useStripGroups(all)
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
          {groups.map((g) => {
            const words = groupTileWords(g)
            const Icon = words.open ? Icons.globe : Icons.lock
            return (
              <ListRow
                key={g.uri}
                title={g.name}
                subtitle={words.subtitle}
                leading={<RowIcon size={32} tone="neutral" icon={<Icon size={16} />} />}
                value={words.members || undefined}
                href={groupPagePath(g.uri)}
                linkAs={Link}
                chevron={false}
                className={s.railRow}
              />
            )
          })}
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
  return (
    <Card tone="tint" color={color} as="section" aria-labelledby={titleId} className={s.featured}>
      <p className={s.featuredKicker}>{featuredKicker(entry)}</p>
      <h2 id={titleId} className={s.featuredName}>
        {entry.name}
      </h2>
      {line && <p className={s.featuredLine}>{line}</p>}
      <Button variant="label" color={color} size="sm" href={challengePath(entry.uri)} linkAs={Link} state={{ join: true, hint: { value: v } }} className={s.featuredJoin}>
        Join
      </Button>
    </Card>
  )
}

