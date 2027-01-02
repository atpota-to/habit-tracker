// You (/profile): your own profile, as others see it (D-63; spec §6 "You";
// artboard D15, the one someone else's profile follows, over D16's level card
// and badges).
//
// The head is the one every profile has (profile/ProfileHead.jsx): your
// picture, name and handle (your app profile wins field by field over
// Bluesky's, utils/profile.js), the badge you wear and the supporter mark in
// the name's own line of text, held to its last word, your bio, your level,
// your streak only when you show it (D-10), followers and following, then
// Edit profile and Share. Level with the picture are the two ways on from
// here: Settings, where every setting is, and Notifications.
//
// Then Trackers | Check-ins | Badges, a view each at /profile,
// /profile?tab=check-ins and /profile?tab=badges (nav.js#youPath):
//   Trackers    your public trackers as the tiles others see, each a press
//               from its page, and a line that counts the ones left out;
//   Check-ins   your public check-ins as the feed draws them, from the store
//               (hooks/useYouFeed: at once, and offline), with the likes and
//               replies once the AppView has them;
//   Badges      the level card with your check-in streak and your badges,
//               both opening Achievements, and the badge you wear.
// The Support card ends the page for someone who doesn't support the app
// (D-47), and the Invite card is over the tabs (D-71), saying that nobody else
// sees it.
//
// What is yours alone is never on it: a tracker off your profile or in a
// space, and a form's private columns (hooks/useFriendsFeed#useOwnItems). The
// level is your own, which private spaces can lift over what others read.
import { useId, useMemo, useRef } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { Board, Button, Empty, IconButton, Icons, LevelCard, List, ListRow, Loading, Section, Skeleton, Swap } from '../../ui'
import { Screen, ScreenBody } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { ACHIEVEMENTS_PATH, EDIT_PROFILE_PATH, NEW_TRACKER_PATH, NOTIFICATIONS_PATH, SETTINGS_PATH, TRACKERS_PATH, profilePath, trackerPath, youPath } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useLeveling } from '../../hooks/useLeveling.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useOwnItems } from '../../hooks/useFriendsFeed.js'
import { useSupportInfo } from '../../hooks/useSupportInfo.js'
import { useIsSupporter } from '../../hooks/useSupporters.js'
import { FromYouLink } from '../../hooks/useYouBack.js'
import { useYouFeed } from '../../hooks/useYouFeed.js'
import { useYouFollows } from '../../hooks/useYouFollows.js'
import { useYouStreak } from '../../hooks/useYouStreak.js'
import { unreadCount, useNotifications } from '../../state/notificationStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { entriesFromItems } from '../../utils/feedItem.js'
import { bestStreak, isPeopleTab, levelChip, notShownWords, ownPublicTrackers, profileTab, streakWords, tileLabel, tileNames, trackerTile } from '../../utils/friendsProfile.js'
import { publicOccurrences } from '../../utils/privateCheckins.js'
import { effectiveProfile } from '../../utils/profile.js'
import { badgeGallery, badgesWord, levelCardProps, showStreakOf, stackOrder, streakNote, youName } from '../../utils/youSettings.js'
import FeedSkeleton from '../friends/FeedSkeleton.jsx'
import ReadFailed from '../friends/ReadFailed.jsx'
import { profileLink, shareLink } from '../friends/share.js'
import InviteCard from '../invite/InviteCard.jsx'
import CheckinList from '../profile/CheckinList.jsx'
import { ProfileHead, ProfileTabs } from '../profile/ProfileHead.jsx'
import PublicTiles from '../profile/PublicTiles.jsx'
import p from '../profile/Profile.module.css'
import { BadgeIcon, BadgeStack } from './BadgeIcon.jsx'
import LoadFailed from './LoadFailed.jsx'
import SupportCard from './SupportCard.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import s from './You.module.css'

const NBSP = '\u00a0'

/** Settings and Notifications, as Home's head draws its own pair. */
function Tools({ desktop }) {
  const { items, lastSeen } = useNotifications()
  const unread = unreadCount(items, lastSeen)
  return (
    <>
      <Button variant={desktop ? 'outline' : 'secondary'} size="sm" pill icon={<Icons.sliders size={18} />} href={SETTINGS_PATH} linkAs={Link}>
        Settings
      </Button>
      <IconButton
        label={unread > 0 ? `Notifications, ${unread} new` : 'Notifications'}
        icon={<Icons.bell size={20} />}
        variant={desktop ? 'outline' : 'fill'}
        badge={unread > 0}
        href={NOTIFICATIONS_PATH}
        linkAs={FromYouLink}
      />
    </>
  )
}

function Head({ titleId, wearing, desktop, chips, chipLoading }) {
  const { session } = useAuth()
  const { profile } = useTrackers()
  const mine = effectiveProfile(profile?.value, session)
  const avatarUrl = useAvatarUrl(session?.did, mine.avatarBlob, mine.bskyAvatarUrl)
  const { name, showHandle } = youName(profile?.value, session)
  const support = useSupportInfo()
  const listed = useIsSupporter(session?.did || null)
  const supporter = support.isSupporter || listed
  const { followers, following } = useYouFollows()
  // By DID: the lists open at once and offline (a handle would need looking
  // up first, and a failed lookup would call your own account missing).
  const actor = session?.did || session?.handle
  const share = () => shareLink({ url: profileLink({ did: session?.did, handle: session?.handle }), title: name }, 'Profile link')
  return (
    <ProfileHead
      beside={<Tools desktop={desktop} />}
      avatarName={name}
      avatarUrl={avatarUrl}
      title={
        <div className={`${p.name} ${s.nameLine}`}>
          <h1 id={titleId} className={s.name}>
            {name}
          </h1>
          {(wearing || supporter) && (
            // Text with the name: a no-break space, then each badge, kept
            // together, so the badges end the name's last line.
            <span className={s.wornHold}>
              {wearing && (
                <>
                  {NBSP}
                  <span className={s.worn} role="img" aria-label={`Wearing ${wearing.name}`}>
                    <BadgeIcon id={wearing.id} size={24} />
                  </span>
                </>
              )}
              {supporter && (
                <>
                  {NBSP}
                  <SupporterBadge own className={s.supporter} />
                </>
              )}
            </span>
          )}
        </div>
      }
      handle={showHandle ? <p className={p.handle}>@{session.handle}</p> : null}
      bio={mine.description}
      chips={chips}
      chipLoading={chipLoading}
      followers={actor ? { ...followers, href: profilePath(actor, 'followers') } : null}
      following={actor ? { ...following, href: profilePath(actor, 'following') } : null}
      actions={
        <>
          <Button variant="secondary" size="md" full href={EDIT_PROFILE_PATH} linkAs={Link}>
            Edit profile
          </Button>
          <IconButton label="Share profile" icon={<Icons.share size={20} />} size="lg" className={p.share} onClick={share} />
        </>
      }
    />
  )
}

/** Your public trackers, as the tiles others see. */
function TrackersTab({ own, now }) {
  const { trackers } = useTrackers()
  const headId = useId()
  const mine = useMemo(() => ownPublicTrackers(trackers), [trackers])
  const entries = useMemo(() => entriesFromItems(own), [own])
  const left = notShownWords(mine)
  if (!mine.rows.length) {
    return left ? (
      <Empty
        icon={<Icons.eyeOff size={22} />}
        title="No public trackers"
        action={
          <Button variant="secondary" size="sm" href={TRACKERS_PATH} linkAs={Link}>
            Open Trackers
          </Button>
        }
      >
        {left}
      </Empty>
    ) : (
      <Empty
        icon={<Icons.plus size={22} />}
        title="No trackers yet"
        action={
          <Button variant="secondary" size="sm" href={NEW_TRACKER_PATH} linkAs={Link}>
            New tracker
          </Button>
        }
      >
        Your public trackers show here.
      </Empty>
    )
  }
  const names = tileNames(mine.rows)
  const tiles = mine.rows.map((row, i) => {
    const tile = trackerTile(row, entries[row.uri] || [], now)
    return { row, tile, name: names[i], href: trackerPath(row.uri), linkLabel: tile.value != null ? tileLabel({ ...tile, title: names[i] }) : names[i] }
  })
  return (
    <section aria-labelledby={headId}>
      <h2 id={headId} className="sr">
        Public trackers
      </h2>
      <PublicTiles labelledBy={headId} tiles={tiles} />
      {left && <p className={s.left}>{left}</p>}
    </section>
  )
}

/** Your public check-ins, as the feed's cards. */
function CheckinsTab({ own, now, desktop }) {
  const { session } = useAuth()
  const feed = useYouFeed(own, { now })
  return (
    <CheckinList
      cards={feed.cards}
      viewerDid={session?.did || null}
      now={now}
      desktop={desktop}
      hasMore={feed.hasMore}
      loadMore={feed.loadMore}
      // The cards are this device's own.
      moreNeedsNet={false}
      notice={
        feed.failed && feed.cards.length > 0 ? (
          <ReadFailed onRetry={feed.refresh} busy={feed.refreshing} offline="Likes and replies show when you’re back online.">
            Couldn’t load likes and replies.
          </ReadFailed>
        ) : null
      }
      empty={
        <Empty icon={<Icons.people size={22} />} title="No public check-ins yet">
          What you log on a public tracker shows here.
        </Empty>
      }
    />
  )
}

/** Your level, your badges and the one you wear. `streakShown`: the head already says the streak. */
function BadgesTab({ leveling, earned, wear, wearing, streakShown }) {
  const streak = useYouStreak()
  const card = levelCardProps(leveling)
  const note = streakShown ? '' : streakNote(streak)
  return (
    <div className={p.badges}>
      <div className={s.progress}>
        <LevelCard
          level={card.level}
          title={card.title}
          xpToNext={card.xpToNext}
          nextLevel={card.nextLevel}
          progress={card.progress}
          label={card.label}
          note={note || undefined}
          href={ACHIEVEMENTS_PATH}
          linkAs={FromYouLink}
        />
        <ListRow
          as="div"
          variant="filled"
          className={s.badgesRow}
          title={<span className={s.badgesTitle}>{badgesWord(earned.length)}</span>}
          leading={earned.length ? <BadgeStack ids={stackOrder(wear, wearing)} /> : <BadgeIcon id="firstSteps" locked />}
          href={ACHIEVEMENTS_PATH}
          linkAs={FromYouLink}
        />
      </div>
      <Section title="The badge you wear" headingLevel={2}>
        {wearing ? (
          <List label="Badge">
            <ListRow title={wearing.name} subtitle={wearing.how} leading={<BadgeIcon id={wearing.id} size={44} />} />
          </List>
        ) : (
          <p className={p.quiet}>{earned.length ? 'You haven’t chosen a badge to wear. Pick one in Achievements.' : 'The badges you earn can be worn beside your name.'}</p>
        )}
      </Section>
    </div>
  )
}

/** The tab's shapes before the first load lands (a new device with no copy of the account). */
function TabLoading({ tab }) {
  if (tab === 'check-ins') return <FeedSkeleton label="Loading your check-ins" />
  if (tab === 'badges') {
    return (
      <Loading label="Loading your level">
        <div className={s.levelSkeleton}>
          <Skeleton width="55%" height={26} />
          <Skeleton height={8} radius={4} />
          <Skeleton width="40%" height={13} />
        </div>
        <div className={s.badgesSkeleton}>
          <Skeleton circle size={34} />
          <Skeleton width="30%" height={16} />
        </div>
      </Loading>
    )
  }
  return (
    <Loading label="Loading your trackers">
      <Board as="div" min={200} className={`${p.board} ${p.tileSkeletons} ${p.tileSkeletonsBare}`}>
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} radius={24} height="var(--tile-skeleton-h)" />
        ))}
      </Board>
    </Loading>
  )
}

export default function You() {
  const titleId = useId()
  const desktop = !useIsMobile()
  const now = useMinute()
  const [query] = useSearchParams()
  // An address that names no tab of yours is the first one.
  const asked = profileTab(query.get('tab'))
  const tab = asked && !isPeopleTab(asked) ? asked : 'trackers'
  const { status, preferences, checkinSetup, checkinRecords } = useTrackers()
  const leveling = useLeveling()
  const { earned, wear, wearing } = badgeGallery(leveling.earnedIds, leveling.equippedBadge)
  const own = useOwnItems(true)
  // The streak as your profile says it to others: shown only if you chose to,
  // and counted from what is public.
  const streak = useMemo(() => streakWords(bestStreak(showStreakOf(preferences?.value), checkinSetup?.value, publicOccurrences(checkinRecords), now)), [preferences, checkinSetup, checkinRecords, now])

  // Before the first load lands the store is empty, so a tab would read as
  // having nothing: it holds its shapes instead, and if that load failed it
  // says so (they would never fill). The same div in every branch: once a Try
  // again lands, focus goes to what took the failed card's place.
  const wrap = useRef(null)
  const again = useLoadRetry('level', status === 'error', {
    target: () => wrap.current?.querySelector('a, button') || document.getElementById('main'),
  })
  const ready = status === 'ready'
  let content
  if (status === 'error') content = <LoadFailed key={again.attempt} again={again} tab={tab} />
  else if (!ready) content = <TabLoading tab={tab} />
  else if (tab === 'check-ins') content = <CheckinsTab own={own} now={now} desktop={desktop} />
  else if (tab === 'badges') content = <BadgesTab leveling={leveling} earned={earned} wear={wear} wearing={wearing} streakShown={!!streak} />
  else content = <TrackersTab own={own} now={now} />

  return (
    <Screen name="you" labelledBy={titleId}>
      <div className={p.page}>
        <Head titleId={titleId} wearing={wearing} desktop={desktop} chips={ready ? [levelChip(leveling), streak] : []} chipLoading={!ready && status !== 'error'} />
        {!desktop && (
          <div className={s.syncRow}>
            <SyncStatus layout="phone" />
          </div>
        )}
        {/* Yours alone, and it says so: everything else here is what others see. */}
        <InviteCard note="Only you see this." className={s.inviteCard} />
        <ProfileTabs tab={tab} hrefOf={youPath} />
        <ScreenBody className={p.body}>
          <div ref={wrap}>
            <Swap view={tab}>{content}</Swap>
          </div>
          <SupportCard className={s.supportCard} />
        </ScreenBody>
      </div>
    </Screen>
  )
}
