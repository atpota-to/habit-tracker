// Groups and challenges (plan P5.3, P6.10; artboard D12) at /friends/groups.
//
//   - Your challenges: each one you made or joined, its icon on its colour,
//     its rule in words ("Most km in October · 13 days left") and your
//     standing: your rank on a board ("3rd of 6": a private group's board
//     works today), else your own figure ("47.6 km", "17 of 18 days").
//   - Private groups (only where spaces work): each group space, its members
//     and what it is doing together, as a combined total without a target
//     (decision D-9: "268 km together"), then the not-encrypted sentence,
//     verbatim (decision D-8 is still open, so it is the one constant).
//   - Starting soon: public challenges you could join, from the AppView;
//     hidden while it has none (never sample data).
//   - Start something together, the one primary: the phone's foot, the
//     rail on desktop.
//
// Phone: D12, the foot bar in place of the tab bar. Desktop (not drawn):
// the lists in cards, Starting soon and the primary in the rail (DD5's rail
// language).
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, Empty, Icons, List, ListRow, MainColumn, PageColumns, PrivacyNote, Rail, RowIcon, Section, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FRIENDS_PATH, NEW_CHALLENGE_PATH, challengePath, useBack } from '../../app/nav.js'
import { challengeSelfProgress, entriesFor, spaceOf, useTrackers } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useChallengeList } from '../../hooks/useChallengeList.js'
import { useChallengeDiscovery } from '../../hooks/useChallengeDiscovery.js'
import { useGroupBoard, useGroupRows } from '../../hooks/useGroups.js'
import {
  challengeColor,
  colorTrackerFor,
  dayOf,
  groupLine,
  joinedCount,
  longDay,
  phaseOf,
  rowSubtitle,
  standingFor,
  togetherWords,
  whenWords,
} from '../../utils/groups.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import s from './Groups.module.css'

function ChallengeRow({ item, now, myDid }) {
  const { challenge, tracker, participation } = item
  const v = challenge.value || {}
  const board = useGroupBoard(challenge, myDid, !!participation)
  const status = participation ? challengeSelfProgress(challenge) : null
  const standing = participation
    ? standingFor({ v, status, board: board.ranked.length > 1 ? board.ranked : null, entries: tracker ? entriesFor(tracker.uri) : null, now })
    : null
  const { trackers } = useTrackers()
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  return (
    <ListRow
      title={v.name || 'Challenge'}
      subtitle={rowSubtitle(v, now)}
      leading={<RowIcon color={color} icon={<ChallengeIcon challenge={challenge} tracker={tracker} />} />}
      value={
        standing ? (
          <>
            <strong>{standing.strong}</strong> {standing.rest}
          </>
        ) : participation ? undefined : (
          'Not joined'
        )
      }
      chevron={!standing && !!participation}
      href={challengePath(challenge.uri)}
      linkAs={Link}
    />
  )
}

function UnreadRow({ item, online }) {
  return (
    <ListRow
      title={item.state === 'loading' ? <span className="sr">Loading a challenge</span> : 'A challenge you joined'}
      subtitle={item.state === 'loading' ? undefined : online ? 'Its record couldn’t be read. It may have been deleted.' : 'It needs a connection to load.'}
      leading={<RowIcon tone="neutral" icon={<Icons.trophy size={20} />} />}
      href={item.state === 'missing' ? challengePath(item.uri) : undefined}
      linkAs={Link}
    />
  )
}

function YourChallenges({ items, now, myDid, online, desk }) {
  const body = items.length ? (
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
    <Empty title="No challenges yet" headingLevel={3} className={s.empty}>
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
  const line = groupLine({ members: group.members, together, running }) || (v ? '' : 'Nothing running yet')
  return (
    <ListRow
      title={group.name || 'A private group'}
      subtitle={line || undefined}
      leading={<RowIcon tone="neutral" icon={<Icons.lock size={18} />} />}
      href={group.challenge ? challengePath(group.challenge.uri) : undefined}
      linkAs={Link}
    />
  )
}

function PrivateGroups({ groups, myDid, now, desk }) {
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
      <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
        Only members can open a group.
      </PrivacyNote>
    </>
  )
  return desk ? (
    <Card title="Private groups" pad="list" className={s.groupsCard}>
      {body}
    </Card>
  ) : (
    <Section title="Private groups" className={s.section}>
      {body}
    </Section>
  )
}

function soonMeta(item, now) {
  const v = item.value || {}
  const joined = item.joined ? `${joinedCount(item.joined)} joined` : ''
  const when = phaseOf(v, now) === 'upcoming' && dayOf(v.startDate) ? `Starts ${longDay(dayOf(v.startDate))}` : whenWords(v, now)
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
            <span className={s.soonMeta}>{soonMeta(it, now)}</span>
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
  const titleId = useId()
  const back = useBack(FRIENDS_PATH, 'Friends')
  const phone = useIsMobile()
  const now = useMinute()
  const { session } = useAuth()
  const myDid = session?.did || null
  const { online } = useSync()
  useTrackers()
  const { items } = useChallengeList(now)
  const groupState = useGroupRows(now)
  const discovery = useChallengeDiscovery({ exclude: items.map((i) => i.uri), viewerDid: myDid })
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
            <YourChallenges items={listed} now={now} myDid={myDid} online={online} desk={desk} />
            {showGroups && <PrivateGroups groups={groupState.groups} myDid={myDid} now={now} desk={desk} />}
            {phone && discovery.items.length > 0 && <StartingSoon items={discovery.items} now={now} />}
          </MainColumn>
          {desk && (
            <Rail label="Start something together" className={s.rail}>
              {discovery.items.length > 0 && <StartingSoon items={discovery.items} now={now} desk />}
              <Card tone="sunken" className={s.startCard}>
                <p className={s.startLine}>A challenge with anyone on Bluesky, or a private group with people you invite.</p>
                {start}
              </Card>
            </Rail>
          )}
        </PageColumns>
        {phone && <div className={s.foot}>{start}</div>}
      </ScreenBody>
    </Screen>
  )
}
