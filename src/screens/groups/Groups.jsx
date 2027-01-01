// Groups and challenges (plan P5.3, P6.10; artboard D12) at /friends/groups.
//
//   - Your challenges: each one you made or joined, its icon on its colour,
//     its rule in words ("Most km in October · 13 days left") and your
//     standing: your rank on a board ("3rd of 6": a private group's board
//     works today), else your own figure ("47.6 km", "17 of 18 days").
//   - Private groups (only where spaces work): each group space, its members
//     and what it is doing together, as a combined total without a target
//     (decision D-9: "268 km together"), then the not-encrypted sentence,
//     verbatim (decision D-8: `SPACE_COPY.notEncrypted`, the one constant).
//     Each group opens its page (GroupPage.jsx, `?group=<space uri>` on this
//     address): its challenges and their standings, its members (add,
//     remove), delete. New group (the section's action) makes one without a
//     challenge (NewGroup.jsx).
//   - Starting soon: public challenges you could join, from the AppView;
//     hidden while it has none (never sample data), and until the store has
//     loaded your own (it would offer ones you are in).
//   - Start something together, the one primary: the phone's foot, the
//     rail on desktop.
//
// "No challenges yet" is said only once the store has loaded your own
// (hooks/useOwnRecords): until then a row's shape, and after a failed load
// that they couldn't load, with Try again (OwnUnknown.jsx).
//
// Phone: D12, the foot bar in place of the tab bar. Desktop (not drawn):
// the lists in cards, the primary and then Starting soon in the rail (DD5's
// rail language), so Starting soon landing never moves the primary.
import { useId } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { Button, Card, DotLine, Empty, Icons, List, ListRow, MainColumn, PageColumns, PrivacyNote, Rail, RowIcon, ScrollFoot, Section, Skeleton, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { usePageFoot } from '../../app/usePageFoot.js'
import { FRIENDS_PATH, GROUPS_PATH, NEW_CHALLENGE_PATH, NEW_GROUP_PATH, challengePath, groupPagePath, useBack } from '../../app/nav.js'
import { entriesFor, spaceOf, useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useChallengeList } from '../../hooks/useChallengeList.js'
import { useChallengeDiscovery } from '../../hooks/useChallengeDiscovery.js'
import { useGroupBoard, useGroupRows } from '../../hooks/useGroups.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import {
  challengeColor,
  colorTrackerFor,
  groupLine,
  joinedCount,
  longDay,
  phaseOf,
  saidDay,
  standingFor,
  togetherWords,
  whenWords,
} from '../../utils/groups.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import ChallengeLine from './ChallengeLine.jsx'
import GroupPage from './GroupPage.jsx'
import AtGroupPage from './AtGroupPage.jsx'
import AtGroupsSection from './AtGroupsSection.jsx'
import { isSpaceUri } from '../../utils/spaceUri.js'
import OwnUnknown from './OwnUnknown.jsx'
import s from './Groups.module.css'

/**
 * A challenge as a row: its name, its line and your standing on the right.
 * `compact`: drawn to ui/TrackerRow's measure (a 36px tile, its name's
 * weight, 58px), for a row among an area's trackers (screens/area/).
 */
export function ChallengeRow({ item, now, myDid, compact = false }) {
  const { challenge, tracker, participation } = item
  const v = challenge.value || {}
  // The same board the challenge's page draws, so the row and the hero agree ("3rd of 6").
  const board = useChallengeBoard(challenge, { myDid, joined: !!participation, tracker, active: !!participation, now })
  const standing = participation
    ? standingFor({ v, status: board.status, board: board.ranked.length > 1 ? board.ranked : null, entries: tracker ? entriesFor(tracker.uri) : null, now })
    : null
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
        ) : participation ? undefined : (
          'Not joined'
        )
      }
      chevron={!standing && !!participation && !board.loading}
      href={challengePath(challenge.uri)}
      linkAs={Link}
    />
  )
}

// A challenge you joined whose record isn't here: gone (open it to take it
// off your list), hidden by a moderator (D-61: nothing of it is drawn, its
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

function YourChallenges({ items, now, myDid, online, own, desk }) {
  const body = !items.length && own !== 'known' ? (
    <OwnUnknown own={own} className={s.unknown} />
  ) : items.length ? (
    <List label="Your challenges">
      {items.map((it) =>
        it.challenge ? (
          <ChallengeRow key={it.uri} item={it} now={now} myDid={myDid} />
        ) : it.state === 'loading' ? (
          <li key={it.uri} className={s.skeletonRow}>
            <SkeletonRow />
          </li>
        ) : (
          <UnreadRow key={it.uri} item={it} online={online} />
        ),
      )}
    </List>
  ) : (
    <Empty icon={<Icons.trophy size={22} />} title="No challenges yet" headingLevel={3} className={s.empty}>
      Start one with friends, or open one someone shares with you.
    </Empty>
  )
  return desk ? (
    <Card title="Your challenges" pad="list">
      {body}
    </Card>
  ) : (
    <Section title="Your challenges" className={s.section}>
      {body}
    </Section>
  )
}

function GroupRow({ group, myDid, now }) {
  const board = useGroupBoard(group.challenge, myDid)
  const v = group.challenge?.value
  const together = v ? togetherWords(board.rows, v) : ''
  const running = v ? (phaseOf(v, now) === 'ended' ? '' : v.name) : ''
  const line = groupLine({ members: group.members, together, running }) || (v ? '' : group.challengesState === 'loading' ? '' : 'Nothing running yet')
  return (
    <ListRow
      title={group.name || 'A private group'}
      subtitle={line || undefined}
      leading={<RowIcon tone="neutral" icon={<Icons.lock size={18} />} />}
      href={groupPagePath(group.uri)}
      linkAs={Link}
    />
  )
}

function PrivateGroups({ groups, myDid, now, desk }) {
  // A group without a challenge (P6.10): its own short flow.
  const action = { label: 'New group', href: NEW_GROUP_PATH, linkAs: Link }
  const body = (
    <>
      {groups.length ? (
        <List label="Private groups">
          {groups.map((g) => (
            <GroupRow key={g.uri} group={g} myDid={myDid} now={now} />
          ))}
        </List>
      ) : (
        <p className={s.line}>No private groups yet. Start something together and keep it to a group.</p>
      )}
      <PrivacyNote kind="space" fold notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
        Only members can open a group.
      </PrivacyNote>
    </>
  )
  return desk ? (
    <Card title="Private groups" pad="list" action={action} className={s.groupsCard}>
      {body}
    </Card>
  ) : (
    <Section title="Private groups" action={action} className={s.section}>
      {body}
    </Section>
  )
}

function soonMeta(item, now) {
  const v = item.value || {}
  const joined = item.joined ? `${joinedCount(item.joined)} joined` : ''
  const when = phaseOf(v, now) === 'upcoming' && saidDay(v.startDate) ? `Starts ${longDay(saidDay(v.startDate))}` : whenWords(v, now)
  return [when, joined].filter(Boolean).join(' · ')
}

function StartingSoon({ items, now, desk }) {
  const titleId = useId()
  const { trackers } = useTrackers()
  const grid = (
    <ul className={desk ? s.soonStack : s.soonGrid} aria-labelledby={titleId}>
      {items.map((it) => (
        <li key={it.uri}>
          <Link
            to={challengePath(it.uri)}
            state={{ join: true, hint: { value: it.value } }}
            className={s.soonCard}
            data-label={challengeColor({ uri: it.uri, value: it.value }, colorTrackerFor({ uri: it.uri, value: it.value }, null, trackers, spaceOf))}
          >
            <span className={s.soonName}>{it.value?.name || 'A challenge'}</span>
            <span className={s.soonMeta}>
              <DotLine text={soonMeta(it, now)} />
            </span>
          </Link>
        </li>
      ))}
    </ul>
  )
  return (
    <section aria-labelledby={titleId} className={desk ? s.soonCardDesk : s.section}>
      <h2 id={titleId} className={s.soonTitle}>
        Starting soon
      </h2>
      {grid}
    </section>
  )
}

export default function Groups() {
  const [params] = useSearchParams()
  const group = params.get('group')
  // A friends group is a space URI; an Atmosphere Group is named by its
  // handle or DID (docs/GROUPS.md).
  if (group) return isSpaceUri(group) ? <GroupPage key={group} uri={group} /> : <AtGroupPage key={group} groupRef={group} />
  return <GroupsList />
}

function GroupsList() {
  const titleId = useId()
  const back = useBack(FRIENDS_PATH, 'Friends')
  const phone = useIsMobile()
  const footRef = usePageFoot(phone)
  const now = useMinute()
  const { session } = useAuth()
  const myDid = session?.did || null
  const online = useOnline()
  useTrackers()
  const { items } = useChallengeList(now)
  const groupState = useGroupRows(now)
  // Until your own list is known, `exclude` would leave yours in: nothing is read.
  const own = useOwnRecords()
  const discovery = useChallengeDiscovery({ exclude: items.map((i) => i.uri), viewerDid: myDid, enabled: own === 'known' })
  const desk = !phone
  const showGroups = groupState.supported || groupState.groups.length > 0
  // A group's own challenges show under its group, not twice.
  const listed = items.filter((it) => !(it.challenge && spaceOf(it.challenge) && groupState.groups.some((g) => g.challenge?.uri === it.uri)))

  const start = (
    <Button full={phone} href={NEW_CHALLENGE_PATH} linkAs={Link} size={phone ? 'lg' : 'md'}>
      Start something together
    </Button>
  )

  return (
    <Screen name="groups" labelledBy={titleId} className={s.screen} data-tabbar={phone ? 'off' : undefined}>
      <ScreenHeader back={back} title="Groups and challenges" titleId={titleId} />
      <ScreenBody className={s.body}>
        <PageColumns>
          <MainColumn className={s.main}>
            <YourChallenges items={listed} now={now} myDid={myDid} online={online} own={own} desk={desk} />
            <AtGroupsSection desk={desk} />
            {showGroups && <PrivateGroups groups={groupState.groups} myDid={myDid} now={now} desk={desk} />}
            {phone && discovery.items.length > 0 && <StartingSoon items={discovery.items} now={now} />}
          </MainColumn>
          {desk && (
            <Rail label="Start something together" className={s.rail}>
              <Card className={s.startCard}>
                <p className={s.startLine}>
                  {groupState.supported ? 'A challenge with anyone on Bluesky, or a private group with people you invite.' : 'A challenge with anyone on Bluesky.'}
                </p>
                {start}
              </Card>
              {discovery.items.length > 0 && <StartingSoon items={discovery.items} now={now} desk />}
            </Rail>
          )}
        </PageColumns>
        {phone && (
          <ScrollFoot ref={footRef} className={s.foot}>
            {start}
          </ScrollFoot>
        )}
      </ScreenBody>
    </Screen>
  )
}
