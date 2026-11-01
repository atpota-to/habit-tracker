// Groups and challenges (plan P5.3, P6.10; artboard D12) at /friends/groups.
//
//   - Your challenges: each one you made or joined, its icon on its colour,
//     its rule in words ("Most km in October · 13 days left") and your
//     standing: your rank on a board ("3rd of 6": a private group's board
//     works today), else your own figure ("47.6 km", "17 of 18 days").
//   - Private groups (only where spaces work), both kinds (decision D-24):
//     the groups this app made, with their members and what they are doing
//     together, as a combined total without a target (decision D-9: "268 km
//     together"), and the Open Social groups you're in, each by its handle
//     ("rainshadow-riders.opensocial.fyi · 12 members"), "Not added yet" or
//     "Didn’t finish adding" before this app is in it. With the group host
//     lookup off on this device, one row turns it on ("Your groups on
//     opensocial.fyi", Look them up, SPACE_COPY.hostedLookUp beside it); on,
//     the hosted part waits while the host is read, says when the read
//     failed (Try again) and when the host listed more than were read.
//     "No private groups yet" only once your own groups' listing came back
//     whole this session (spaceStore's `ownListing`): until then it waits, and
//     a listing that didn't come back says so with Try again, under the rows
//     there are (a group host's) too, since one of yours may be missing; and
//     Your challenges says a challenge in one of your groups may be missing,
//     never "No challenges yet", while it is out. Read again (Try again,
//     back online), the failed listing stands until the read answers, Try
//     again busy (spacesView#listingShown).
//     Then the one privacy note, its lead and the not-encrypted sentence
//     verbatim (decision D-8: `SPACE_COPY.notEncrypted`). Each group opens
//     its page (GroupPage.jsx, `?group=<space uri>` on this address). New
//     group (the section's action) makes one without a challenge
//     (NewGroup.jsx).
//   - Starting soon: public challenges you could join, from the AppView;
//     hidden while it has none (never sample data), and until the store has
//     loaded your own (it would offer ones you are in).
//   - Start something together, the one primary: the phone's foot, the
//     rail on desktop.
//
// "No challenges yet" is said only once the store has loaded your own
// (hooks/useOwnRecords) and your groups were first listed this session, or
// spaces are known not to work here (spacesView#challengesGroupsWait: a
// challenge in a group is read only once it is listed): until then a row's
// shape, and after a failed load that they couldn't load, with Try again
// (OwnUnknown.jsx).
//
// Phone: D12, the foot bar in place of the tab bar. Desktop (not drawn):
// the lists in cards, the primary and then Starting soon in the rail (DD5's
// rail language), so Starting soon landing never moves the primary.
import { useId, useMemo, useRef, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { Button, Card, Empty, Icons, List, ListRow, Loading, MainColumn, PageColumns, PrivacyNote, Rail, RowIcon, Section, Skeleton, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { FRIENDS_PATH, NEW_CHALLENGE_PATH, NEW_GROUP_PATH, challengePath, groupPagePath, useBack } from '../../app/nav.js'
import { entriesFor, spaceOf, useTrackers } from '../../state/trackerStore.js'
import { lookUpHostedGroups, refreshHosted, refreshSpaces, useSpaces } from '../../state/spaceStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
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
  dayOf,
  joinedCount,
  longDay,
  phaseOf,
  rankedBoard,
  sortGroupRows,
  standingFor,
  togetherWords,
  unreadChallengeWords,
  whenWords,
} from '../../utils/groups.js'
import {
  challengesGroupsShort,
  challengesGroupsWait,
  groupListLine,
  groupsListShort,
  groupsListState,
  groupsNoteLead,
  hostedLookUpTitle,
  hostedLookUpWords,
  hostedReadWords,
  listingShown,
  shownMemberCount,
} from '../../utils/spacesView.js'
import ChallengeIcon from './ChallengeIcon.jsx'
import ChallengeLine from './ChallengeLine.jsx'
import GroupPage from './GroupPage.jsx'
import OwnUnknown from './OwnUnknown.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import s from './Groups.module.css'

function ChallengeRow({ item, now, myDid }) {
  const { challenge, tracker, participation } = item
  const v = challenge.value || {}
  // The same board the challenge's page draws, so the row and the hero agree
  // ("3rd of 6"); one some members' servers didn't answer for gives your own figure.
  const board = useChallengeBoard(challenge, { myDid, joined: !!participation, tracker, active: !!participation, now })
  const ranked = rankedBoard(board)
  const standing = participation
    ? standingFor({ v, status: board.status, board: ranked.length > 1 ? ranked : null, entries: tracker ? entriesFor(tracker.uri) : null, now })
    : null
  const { trackers } = useTrackers()
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  return (
    <ListRow
      title={v.name || 'Challenge'}
      subtitle={<ChallengeLine value={v} now={now} />}
      leading={<RowIcon color={color} icon={<ChallengeIcon challenge={challenge} tracker={tracker} />} />}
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
// off your list), in a group you haven't opened here yet (its page asks
// first), or not reachable just now (open it to try again):
// utils/groups.js#unreadChallengeWords.
function UnreadRow({ item, online }) {
  const { title, subtitle } = unreadChallengeWords(item.state, { online })
  return (
    <ListRow
      title={title}
      subtitle={subtitle}
      leading={<RowIcon tone="neutral" icon={<Icons.trophy size={20} />} />}
      href={challengePath(item.uri)}
      linkAs={Link}
    />
  )
}

// `groupsOut`: the listing of your own groups is out (challengesGroupsShort's
// line, '' when it isn't), so a challenge in one may be missing: said under
// the list, and in place of "No challenges yet" (architecture rule 9).
// `groupsWait`: your groups aren't listed yet this session (or whether
// spaces work here isn't known yet: challengesGroupsWait), so a challenge in
// one isn't read yet: an empty list waits rather than say "No challenges yet".
function YourChallenges({ items, now, myDid, online, own, desk, groupsOut = '', groupsWait = false }) {
  const short = groupsOut ? <ReadFailed className={`${s.line} ${s.challengesShort}`}>{groupsOut}</ReadFailed> : null
  const body = !items.length && (own !== 'known' || (groupsWait && !short)) ? (
    // Waiting on your groups offline (a launch whose spaces check can't answer): that they load once back online.
    <OwnUnknown own={own !== 'known' ? own : online === false ? 'offline' : 'wait'} className={s.unknown} />
  ) : !items.length && short ? (
    short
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
    <Empty title="No challenges yet" headingLevel={3} className={s.empty}>
      Start one with friends, or open one someone shares with you.
    </Empty>
  )
  const after = items.length ? short : null
  return desk ? (
    <Card title="Your challenges" pad="list">
      {body}
      {after}
    </Card>
  ) : (
    <Section title="Your challenges" className={s.section}>
      {body}
      {after}
    </Section>
  )
}

function GroupRow({ group, myDid, now, hostDown }) {
  const board = useGroupBoard(group.challenge, myDid)
  const v = group.challenge?.value
  // A total over the members heard from isn't the group's: none on a partial board.
  const together = v && !board.partial ? togetherWords(board.rows, v) : ''
  const running = v ? (phaseOf(v, now) === 'ended' ? '' : v.name) : ''
  // "Nothing running yet" only once its challenges were read: a read that
  // failed isn't none (architecture rule 9).
  // A read that came back in part (`challengesPartial`) isn't none either.
  const idle = !v && group.challengesState === 'ready' && !group.challengesPartial
  // A member count from a read that came back in part isn't the group's: none then.
  const sp = useSpaces()
  const members = shownMemberCount(group.members, { partial: !!sp.membersPartialBySpace?.[group.uri] })
  const line = groupListLine(group, { members, together, running, idle, hostDown })
  const hosted = group.kind === 'hosted'
  return (
    <ListRow
      title={group.name || (hosted ? group.handle || 'A group' : 'A private group')}
      subtitle={line ? <span className={s.rowLine}>{line}</span> : undefined}
      leading={<RowIcon tone="neutral" icon={hosted && group.open ? <Icons.globe size={18} /> : <Icons.lock size={18} />} />}
      href={groupPagePath(group.uri)}
      linkAs={Link}
    />
  )
}

/**
 * The group host's part of Private groups: with the lookup off on this
 * device, one row to turn it on (what it tells which host beside it); on,
 * it waits while the host is read, says when the read failed (Try again)
 * and when the host listed more groups than were read.
 */
function HostedPart({ hosted, lookup, host, hasRows, online }) {
  const words = hostedReadWords(host)
  const [busy, setBusy] = useState(false)
  const netId = useId()
  const wordsId = useId()
  if (hosted.status === 'off') return null
  if (!lookup) {
    const offline = online === false
    const look = async () => {
      if (busy) return
      if (online === false) {
        pushToast(words.offline, 'info')
        return
      }
      setBusy(true)
      try {
        await lookUpHostedGroups()
      } finally {
        setBusy(false)
      }
    }
    return (
      <>
        <ListRow as="div" title={hostedLookUpTitle(host)} subtitle={<span id={wordsId}>{hostedLookUpWords(host)}</span>} leading={<RowIcon tone="neutral" icon={<Icons.search size={18} />} />} />
        {/* Offline it stays in reach and the line beside it says why (architecture rule 8). Its
            description is what it asks which host (the row above), so tabbing to it says so. */}
        <div className={s.blockAction}>
          <Button
            variant="secondary"
            size="sm"
            onClick={look}
            busy={busy}
            busyLabel="Looking"
            aria-disabled={offline || undefined}
            aria-describedby={offline ? `${wordsId} ${netId}` : wordsId}
          >
            Look them up
          </Button>
          <p id={netId} className={s.line} role="status">
            {offline ? words.offline : ''}
          </p>
        </div>
      </>
    )
  }
  if (hosted.status === 'loading' && !hasRows) {
    return (
      <Loading label={words.loading}>
        <SkeletonRow />
      </Loading>
    )
  }
  if (hosted.status === 'error') {
    return (
      <ReadFailed onRetry={() => refreshHosted({ force: true })} offline={words.offline} className={s.line}>
        {words.failed}
      </ReadFailed>
    )
  }
  if (hosted.status === 'ready' && hosted.truncated) return <p className={s.line}>{words.truncated}</p>
  return null
}

function PrivateGroups({ groups, hosted, lookup, host, myDid, now, online, desk, listing = 'idle' }) {
  // A group without a challenge (P6.10): its own short flow.
  const action = { label: 'New group', href: NEW_GROUP_PATH, linkAs: Link }
  // While the group host is read (or its read failed) the list isn't all of
  // them yet: "No private groups yet" waits for an answer.
  const hostWaits = lookup && (hosted.status === 'loading' || hosted.status === 'error' || hosted.status === 'idle')
  // Your own groups' listing (spaceStore's `ownListing`): "No private groups
  // yet" only once it came back whole this session; until then it waits, and
  // one that didn't come back says so (architecture rule 9: none known isn't none).
  const [retrying, setRetrying] = useState(false)
  const retry = async () => {
    if (retrying) return
    setRetrying(true)
    try {
      await refreshSpaces({ force: true })
    } finally {
      setRetrying(false)
    }
  }
  // A group host's row it has answered for: one only your own listing knows
  // (`known` false) isn't the lookup's answer, so the lookup still shows it waits.
  const hasHosted = groups.some((g) => g.kind === 'hosted' && g.known !== false)
  const shows = groupsListState({ count: groups.length, listing, hostWaits })
  // Rows, but your own groups' listing didn't come back: one of yours may be missing.
  const short = shows === 'list' ? groupsListShort({ count: groups.length, listing }) : null
  const body = (
    <>
      {shows === 'list' ? (
        <List label="Private groups">
          {groups.map((g) => (
            <GroupRow key={g.uri} group={g} myDid={myDid} now={now} hostDown={hosted.status === 'error'} />
          ))}
        </List>
      ) : shows === 'failed' ? (
        <ReadFailed onRetry={retry} busy={retrying} offline="Your groups need a connection." className={s.line}>
          Couldn’t load your groups.
        </ReadFailed>
      ) : shows === 'waiting' ? (
        <Loading label="Loading your groups">
          <SkeletonRow />
        </Loading>
      ) : shows === 'host' ? null : (
        <p className={s.line}>No private groups yet. Start something together and keep it to a group.</p>
      )}
      {short && (
        <ReadFailed onRetry={retry} busy={retrying} offline={short.offline} className={s.line}>
          {short.online}
        </ReadFailed>
      )}
      <HostedPart hosted={hosted} lookup={lookup} host={host} hasRows={hasHosted} online={online} />
      <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.spaceNote}>
        {groupsNoteLead(groups)}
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
  const [params] = useSearchParams()
  const group = params.get('group')
  if (group) return <GroupPage key={group} uri={group} />
  return <GroupsList />
}

function GroupsList() {
  const titleId = useId()
  const back = useBack(FRIENDS_PATH, 'Friends')
  const phone = useIsMobile()
  const now = useMinute()
  const { session } = useAuth()
  const myDid = session?.did || null
  const { online } = useSync()
  useTrackers()
  const sp = useSpaces()
  // Your own groups' listing as the page draws it: read again after it
  // failed, the failure stands until the read answers (listingShown).
  const settled = useRef(null)
  if (sp.ownListing === 'ready' || sp.ownListing === 'error') settled.current = sp.ownListing
  else if (sp.ownListing === 'idle') settled.current = null
  const listing = listingShown(sp.ownListing, settled.current)
  const { items } = useChallengeList(now)
  const groupState = useGroupRows(now)
  // Until your own list is known, `exclude` would leave yours in: nothing is
  // read. Your challenges in your groups too: a load folding in a set of
  // groups the last one didn't merge is waited for (final sweep S6).
  const own = useOwnRecords({ spaces: true })
  const discovery = useChallengeDiscovery({ exclude: items.map((i) => i.uri), viewerDid: myDid, enabled: own === 'known' })
  const desk = !phone
  const showGroups = groupState.supported || groupState.groups.length > 0
  const groups = useMemo(() => sortGroupRows(groupState.groups), [groupState.groups])
  // The host the lookup asks: the one this app's server names, else one a group came from.
  const host = sp.capabilities?.groupHosts?.[0] || groups.find((g) => g.kind === 'hosted' && g.host)?.host || undefined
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
            <YourChallenges
              items={listed}
              now={now}
              myDid={myDid}
              online={online}
              own={own}
              desk={desk}
              // Not only where groups show: a first launch whose spaces check got
              // no answer shows none, and its groups weren't listed either.
              groupsOut={challengesGroupsShort(listing)}
              groupsWait={challengesGroupsWait({ status: sp.status, listing })}
            />
            {showGroups && (
              <PrivateGroups groups={groups} hosted={groupState.hosted} lookup={groupState.lookup} host={host} myDid={myDid} now={now} online={online} desk={desk} listing={listing} />
            )}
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
        {phone && <div className={s.foot}>{start}</div>}
      </ScreenBody>
    </Screen>
  )
}
