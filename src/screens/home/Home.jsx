// Home (plan P3.1 to P3.3; spec §6; artboards D1, D1b, DD1): the next
// check-in, what is still to come, today and this week.
//
// Phone (D1, D1b): the greeting and date with "+ Log" and the bell; last
// night's leftovers; the hero for the check-in due soonest (Start, or Space)
// with the rest as rows under it; "So far today"; on Mondays "A new week";
// before noon "Last night"; and the friends strip.
// Desktop (DD1): the same head, the wide hero, the week as a ledger, and a
// rail with friends today and the challenge you're in.
//
// The states the artboards don't draw (spec §5 CheckinHero, §6): nothing due
// (the next check-in as the smaller upcoming hero, or a quiet card for a later
// day, with today's trackers each logged in one tap), random and count
// check-ins ("2 of 3 today", "One is waiting"), several check-ins, none at all
// (D-15: today's trackers and a quiet "Set up a check-in"), no trackers yet,
// every tracker archived, only projects, an offline first launch, loading and
// a failed first load. The running clock is the shell's.
//
// All of it is derived by utils/homeModel.js through hooks/useHomeModel.js.
// The h1 is the greeting, so the tab names the place: "Home · [App name]".
import { useId, useRef } from 'react'
import { Link } from 'react-router-dom'
import {
  Button,
  Card,
  Empty,
  IconButton,
  Icons,
  Ledger,
  ListRow,
  Loading,
  MainColumn,
  PageColumns,
  Rail,
  Skeleton,
  SkeletonRow,
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { useShortcuts } from '../../app/keyboard.js'
import { openLogSheet } from '../../app/overlays.js'
import { NEW_TRACKER_PATH, TRACKERS_PATH, checkinSetupPath } from '../../app/nav.js'
import { useHomeModel } from '../../hooks/useHomeModel.js'
import { useHomeFriends } from '../../hooks/useHomeFriends.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { titleFor, useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useElementWidth } from '../../hooks/useElementWidth.js'
import { useCheckinDevice } from '../../state/checkinDevice.js'
import { useSync } from '../../state/syncStore.js'
import { unreadCount, useNotifications } from '../../state/notificationStore.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import { dateLine, greetingFor, listWords, notedLedger, partOfDay } from '../../utils/homeModel.js'
import { useTrackers } from '../../state/trackerStore.js'
import { connectionNoteWords } from '../tracker/settings/connectionNote.js'
import HomeCheckins, { startCheckin } from './HomeCheckins.jsx'
import { LastNight, NewWeek, SoFarToday, TodayTrackers } from './HomeToday.jsx'
import { FriendsCard, FriendsStrip } from './HomeFriends.jsx'
import HomeChallenge, { useRailChallenge } from './HomeChallenge.jsx'
import s from './Home.module.css'

// DD1's ledger columns (1440: a 740px card body) and the tighter set a 1280
// main column needs (a 580px body), picked by the card's measured width.
const LEDGER_WIDE = { minWidth: 620, nameWidth: 132, summaryWidth: 118 }
const LEDGER_TIGHT = { minWidth: 572, nameWidth: 112, summaryWidth: 100 }
const LEDGER_WIDE_FROM = 680

function HeadActions({ desktop, unread }) {
  const bellLabel = unread > 0 ? `Notifications, ${unread} new` : 'Notifications'
  return (
    <>
      <Button
        variant={desktop ? 'outline' : 'secondary'}
        size="sm"
        pill
        icon={<Icons.plus size={16} />}
        onClick={() => openLogSheet()}
        aria-haspopup="dialog"
      >
        {desktop ? 'Log something' : 'Log'}
      </Button>
      <IconButton
        label={bellLabel}
        icon={<Icons.bell size={20} />}
        variant={desktop ? 'outline' : 'fill'}
        badge={unread > 0}
        href="/notifications"
        linkAs={Link}
      />
    </>
  )
}

function HomeLoading({ desktop }) {
  return (
    <Loading label="Loading your day" className={s.first}>
      <div className={s.loading}>
        <Skeleton height={desktop ? 200 : 300} radius={desktop ? 30 : 32} />
        <SkeletonRow />
        <SkeletonRow />
        <SkeletonRow />
      </div>
    </Loading>
  )
}

function SetUpCheckin() {
  return (
    <div className={s.setUp}>
      <Button variant="text" size="sm" href={checkinSetupPath('new')} linkAs={Link} iconEnd={<Icons.chevronRight size={16} />}>
        Set up a check-in
      </Button>
    </div>
  )
}

function FirstDay() {
  return (
    <Empty
      className={s.first}
      icon={<Icons.plus size={22} />}
      title="Nothing to track yet"
      action={
        <Button href={NEW_TRACKER_PATH} linkAs={Link} icon={<Icons.plus size={18} />}>
          New tracker
        </Button>
      }
    >
      Make your first tracker. Then log it here in one tap, or let a check-in ask you about it.
    </Empty>
  )
}

// Every tracker archived: nothing is "to track yet", it is all put away.
function AllArchived({ count }) {
  return (
    <Empty
      className={s.first}
      title={count === 1 ? 'Your tracker is archived' : 'Every tracker is archived'}
      action={
        <Button variant="secondary" href={TRACKERS_PATH} linkAs={Link} state={{ openArchived: true }}>
          See archived trackers
        </Button>
      }
    >
      Unarchive one to log it here again, or make a new one.
    </Empty>
  )
}

// Offline, with a snapshot this device never read the account into (saved
// after a first load that failed): the trackers may well exist, they just
// haven't loaded on this device yet. A snapshot from a load is the account as
// it is, so an empty one is Nothing to track yet, or every tracker archived.
function NotLoadedOffline() {
  return (
    <Empty className={s.first} icon={<Icons.alert size={22} />} title="Your trackers haven’t loaded yet" live>
      This device needs a connection once to load them. Then Home works offline.
    </Empty>
  )
}

// The failed first load is said here, so the app's toast stands aside while
// this card is up and the card announces itself (hooks/useLoadRetry). Offline,
// Try again could only fail: the account loads by itself when the device is
// back online.
function LoadFailed({ offline = false, again }) {
  return (
    <Empty
      className={s.first}
      icon={<Icons.alert size={22} />}
      title="Your trackers didn’t load"
      live
      action={
        offline ? undefined : (
          <Button ref={again.ref} variant="secondary" busy={again.busy} busyLabel="Loading" onClick={again.retry}>
            Try again
          </Button>
        )
      }
    >
      {offline ? 'They load when you’re back online.' : 'Check the connection and try again.'}
    </Empty>
  )
}

// Only projects: they aren't logged in one tap, so Home points to them.
function ProjectsOnly({ names }) {
  return (
    <ListRow
      as="div"
      variant="card"
      className={s.quietCard}
      title={names.length === 1 ? 'Your project' : 'Your projects'}
      subtitle={`${names.length <= 3 ? listWords(names) : `${names.length} projects`} · on Trackers`}
      href={TRACKERS_PATH}
      linkAs={Link}
    />
  )
}

/** The week ledger in its card, with DD1's columns when the card is wide enough. */
function WeekCard({ L }) {
  const ref = useRef(null)
  const width = useElementWidth(ref)
  const cols = width >= LEDGER_WIDE_FROM ? LEDGER_WIDE : LEDGER_TIGHT
  return (
    <Card title="This week" pad="lg" action={{ label: 'All trackers', href: TRACKERS_PATH, linkAs: Link }}>
      <div ref={ref} className={s.measure}>
        <Ledger
          caption={L.caption}
          days={L.days}
          groups={L.groups}
          footnote={L.footnote}
          footnoteKind={L.footnoteKind}
          words={L.words}
          linkAs={Link}
          {...cols}
          scrollLabel="This week, scrolls sideways"
        />
      </div>
    </Card>
  )
}

const inSpace = (t) => isSpaceUri(t?.uri) || !!t?.space

/** Each connected tracker's note words (connectionNote.js), by its URI, for the ledger. */
function useLedgerNotes() {
  const { trackers, connectionNotes } = useTrackers()
  const out = {}
  for (const [uri, note] of Object.entries(connectionNotes || {})) {
    const words = connectionNoteWords(note, (trackers || []).find((t) => t.uri === uri)?.value?.connection)
    if (words) out[uri] = words
  }
  return out
}

export default function Home() {
  const titleId = useId()
  useDocumentTitle(titleFor('Home'))
  const home = useHomeModel()
  const isMobile = useIsMobile()
  const desktop = !isMobile
  const { online } = useSync()
  const { items: notes, lastSeen } = useNotifications()
  const { keyboardShortcuts } = useCheckinDevice()
  const { now, checkins, status, did, counts } = home
  const friends = useHomeFriends(now, did)
  const railChallenge = useRailChallenge(now)

  const hero = checkins.hero
  // Space starts what the dark card offers (spec §8): the hero, or the
  // upcoming one today that can start early.
  const lead = hero || (checkins.upcoming?.today && checkins.upcoming.startable ? checkins.upcoming : null)
  useShortcuts({ Space: lead ? () => void startCheckin(lead) : undefined })

  const unread = unreadCount(notes, lastSeen)
  const loading = status === 'loading' || status === 'idle'
  const failed = status === 'error'
  const settled = !loading && !failed
  // Try again on the failed-load card; once the load lands focus waits on <main>.
  const again = useLoadRetry('home', failed)
  // Nothing live to show: say which of the reasons it is.
  const empty = settled && !home.hasTrackers
  const offlineFirst = empty && !counts.archived && !home.loadedBefore && online === false
  const projectsOnly = settled && counts.live > 0 && counts.live === counts.projects
  // With a check-in to do, the day reads as "So far today"; without one (or
  // with none at all), today's trackers each take one tap (D-15).
  const direct = !hero
  const startKey = desktop && keyboardShortcuts ? 'Space' : undefined
  const layout = desktop ? 'desktop' : 'phone'
  // A connected tracker that isn't counting new ones: its row says so in
  // place of its days and its week (homeModel#notedLedger).
  const L = notedLedger(home.ledger, useLedgerNotes())
  const hasToday = home.today.all.length > 0
  // The not-encrypted sentence once a screen: under today's list when it
  // shows a tracker in a space, else on a group challenge's card.
  const todaySpaced = direct && home.today.all.some(inSpace)

  const checkinBlock = <HomeCheckins checkins={checkins} layout={layout} startKey={startKey} onLetGo={home.letGo} />

  let body
  if (failed) body = <LoadFailed key={again.attempt} offline={online === false} again={again} />
  else if (loading) body = <HomeLoading desktop={desktop} />
  else if (offlineFirst) body = <NotLoadedOffline />
  else if (empty && counts.archived) body = <AllArchived count={counts.archived} />
  else if (empty) body = <FirstDay />

  const page = (content) => (
    <Screen name="home" labelledBy={titleId}>
      <ScreenHeader
        className={[s.head, s[`greet-${partOfDay(now)}`]].join(' ')}
        title={greetingFor(now)}
        kicker={dateLine(now)}
        titleId={titleId}
        actions={<HeadActions desktop={desktop} unread={unread} />}
      />
      <ScreenBody className={s.body}>{content}</ScreenBody>
    </Screen>
  )

  if (!desktop) {
    return page(
      <div className={s.stack}>
        {body || (
          <>
            {checkinBlock}
            {direct ? (
              <TodayTrackers today={home.today} now={now} sectionClassName={s.block} />
            ) : (
              <SoFarToday items={home.soFar} className={s.block} />
            )}
            {projectsOnly && <ProjectsOnly names={counts.projectNames} />}
            <NewWeek items={home.newWeek} className={s.newWeek} />
            <LastNight item={checkins.lastNight} className={s.lastNight} />
            {!checkins.hasCheckins && <SetUpCheckin />}
          </>
        )}
        {settled && !offlineFirst && <FriendsStrip {...friends} className={s.stripGap} />}
      </div>,
    )
  }

  return page(
    <PageColumns>
      <MainColumn>
        {body || (
          <>
            {checkinBlock}
            {direct && hasToday && (
              <Card pad="list" className={s.todayCard}>
                {/* Where the ledger's footnote says who sees what, the rows don't repeat it. */}
                <TodayTrackers today={home.today} now={now} offProfile={L.empty} />
              </Card>
            )}
            {projectsOnly && <ProjectsOnly names={counts.projectNames} />}
            <LastNight item={checkins.lastNight} />
            {!L.empty && <WeekCard L={L} />}
            {!checkins.hasCheckins && <SetUpCheckin />}
          </>
        )}
      </MainColumn>
      {/* Only once the account has loaded, as the phone strip: before that
          an empty follow list is "not read", not "nobody followed". */}
      {settled && !offlineFirst && (
        <Rail label="Friends and challenges">
          <FriendsCard {...friends} />
          {railChallenge && <HomeChallenge picked={railChallenge} now={now} pendingAt={checkins.pendingAt} spaceNote={!todaySpaced} />}
        </Rail>
      )}
    </PageColumns>,
  )
}
