// Someone's profile (plan P5.2; spec §6; artboard D15) at the kept
// /profile/:actor and /profile/:actor/:tab, where `:actor` is a DID or a
// handle.
//
// The head: back to Friends, More (report, block, invite to a challenge,
// open on Bluesky), their avatar, name, handle and bio (their custom profile
// wins field by field over Bluesky's, utils/profile.js), their level chip,
// their streak only if they chose to show it (D-10, D-16), followers and
// following (each a list of its own), Follow and Share. Then Trackers |
// Check-ins | Badges: their public trackers as tiles, each one a "Track this
// too" away, with this week's figures (hooks/usePeopleWeek), Report in its
// More menu (the one report sheet, screens/moderation) and, at a press,
// Discover's sheet of what it tracks (friends/DiscoverSheet); their public
// check-ins as the feed draws them; their level and the badge they wear.
//
// Everything here is public, read from the AppView or straight off their
// PDS. The AppView can be unset (each part says it is coming online), set
// but not yet indexing (an empty answer then proves nothing, so each part
// hedges and no count prints a 0, hooks/useFriendsAppView), or offline (each
// part says so). A read that came back with an error says so, with Try
// again. A blocked account shows only that it is blocked, with Unblock (until
// the store has loaded your blocks, hooks/useOwnRecords, the AppView's row of
// your block counts too), which says so in a toast with Undo and, as the
// banner and its button go, moves focus to Follow; an account that blocked
// you (once the AppView can say, hooks/useChallengeBlocks#useBlockedBy)
// shows only that the profile isn't available, and nothing of theirs (week,
// streak, level) is read until that read has answered. A block read that
// failed holds every tab on its failed state, with Try again, which reads
// everything again (as coming back online does). Their followers and
// following lists wait for it the same way.
//
// An account with nothing of this app's in its repo (D-56: its own host's
// word, hooks/useUserProfile's `here`, and nothing of theirs found anywhere
// else) is not here yet: the page says so once, with Invite them, in place
// of the tabs, and the head drops its level and counts. Follow stays, so
// they show in Following once they start. A host that didn't answer says
// nothing, and the page is as it would be for anyone.
//
// Your own DID or handle goes to You (/profile), which another group builds;
// your own followers and following lists (/profile/<you>/followers) stay
// here, so You can link to them.
//
// Signed out (a shared link, P6.19, D-22: app/PublicLayout draws the way in)
// the page reads the same public data and writes nothing: no Follow (in the
// head or on the people lists), no Track this too and no tile menus
// (PublicTiles; a tile's sheet only reads), the cards read only (FriendCard,
// with no block menu), and More holds only Open on Bluesky. Share stays (the
// share sheet or the clipboard) and moves up beside More, as Follow's row is
// gone. A profile is the root of a shared link: Back is nav.js#usePublicBack
// (on a phone "What is Ethogram?" to the landing, drawn as a text link, on
// desktop none). Its tabs are views of the one page: a press replaces the
// address rather than pushing it, so a cold visit stays cold
// (nav.js#isPushed) and Back never steps through the tabs. Any DID or
// handle is just a profile, yours too. The tab names the page ("Mira Okafor ·
// Ethogram").
import { forwardRef, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, Navigate, useLocation, useParams } from 'react-router-dom'
import {
  Avatar,
  BackLink,
  Board,
  Button,
  Chip,
  Empty,
  IconButton,
  Icons,
  LevelCard,
  List,
  ListRow,
  Loading,
  Menu,
  Section,
  Segmented,
  Skeleton,
  SkeletonRow,
  SkeletonText,
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { FIRST_OF_VISIT, FRIENDS_PATH, NEW_CHALLENGE_PATH, YOU_PATH, go, isMe, isPushed, profilePath, useBack, usePublicBack } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { usePeopleStreak } from '../../hooks/usePeopleStreak.js'
import { usePeopleWeek } from '../../hooks/usePeopleWeek.js'
import { useResolvedActor } from '../../hooks/useResolvedDid.js'
import { markAppViewLive, useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { useFriendsOccurrences } from '../../hooks/useFriendsOccurrences.js'
import { useUserProfile } from '../../hooks/useUserProfile.js'
import { useUserLevel } from '../../hooks/useUserLevel.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { unblockAccount, useBlockedBy, useChallengeBlocks } from '../../hooks/useChallengeBlocks.js'
import { useOwnGraph } from '../../hooks/useOwnRecords.js'
import { useModerated, withTaken } from '../../hooks/useModerated.js'
import { useModerator } from '../../hooks/useModerator.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { blockUser, blueskyHas, isFollowing, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { loadRelationship } from '../../services/feedService.js'
import { levelingFromXp } from '../../utils/leveling.js'
import { wornBadge } from '../../utils/youSettings.js'
import { levelWords } from '../../utils/levelText.js'
import { entriesFromItems } from '../../utils/feedItem.js'
import { stillOnBluesky } from '../../utils/bskyGraph.js'
import { notHere, notHereWords } from '../../utils/friendsBluesky.js'
import { cardGate, cardWords, clusterItems, decorateAppItem } from '../../utils/friendsFeed.js'
import { PROFILE_TABS, countWords, isPeopleTab, levelChip, profileTab, streakWords, tileLabel, tileNames, trackerTile } from '../../utils/friendsProfile.js'
import DiscoverSheet from '../friends/DiscoverSheet.jsx'
import FriendCard from '../friends/FriendCard.jsx'
import { BadgeIcon } from '../you/BadgeIcon.jsx'
import SupporterBadge from '../you/SupporterBadge.jsx'
import FeedSkeleton from '../friends/FeedSkeleton.jsx'
import { useOlder } from '../friends/useOlder.js'
import { inviteLink, profileLink, shareLink } from '../friends/share.js'
import PublicTiles from './PublicTiles.jsx'
import FollowButton from './FollowButton.jsx'
import { useModeration, personWords } from './Moderation.jsx'
import MissingRecord from '../shared/MissingRecord.jsx'
import { moderatorItems, reportItem } from '../moderation/items.jsx'
import { TakenDown } from '../moderation/TakenDown.jsx'
import { itemsShown, standingWords, trackersShown } from '../../utils/moderator.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { APP_NAME } from '../auth/Brand.jsx'
import s from './Profile.module.css'

export { FollowButton }

const modified = (e) => e && (e.defaultPrevented || e.button > 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)

/* ==========================================================================
   The route: who, which tab, or You
   ========================================================================== */

export default function Profile() {
  const { actor = '', tab: tabParam } = useParams()
  const location = useLocation()
  const { session } = useAuth()
  const tab = profileTab(tabParam)
  const me = isMe(actor, { did: session?.did, handle: session?.handle })
  // Your own handle needs no resolving (a link to your own followers by
  // handle never reads "Can't find this account"): the session has your DID.
  const { did, status, retry } = useResolvedActor(me && session?.did ? session.did : actor)
  const hint = location.state?.hint || null
  // The URL's handle is the best name we have until their profile lands.
  const urlHandle = actor && !actor.startsWith('did:') ? actor.replace(/^@/, '') : ''
  // Only a hint that names someone seeds the head; an empty one would stand
  // in for "the profile has landed" and hide the loading state.
  const actorHint = useMemo(() => {
    const h = { handle: hint?.handle || urlHandle || undefined, displayName: hint?.displayName || undefined, avatar: hint?.avatar || undefined }
    return h.handle || h.displayName || h.avatar ? h : null
  }, [hint?.handle, hint?.displayName, hint?.avatar, urlHandle])

  if (me && !isPeopleTab(tab)) return <Navigate to={YOU_PATH} replace />
  if (tab === null) return <NoSuchPage actor={actor} />
  if (status !== 'ready' || !did) return <Missing actor={actor} status={status} retry={retry} />
  if (isPeopleTab(tab)) return <PeopleList key={`${did}-${tab}`} did={did} actor={actor} tab={tab} hint={actorHint} />
  return <ProfileView key={did} did={did} actor={actor} tab={tab} hint={actorHint} />
}

function NoSuchPage({ actor }) {
  const titleId = useId()
  const back = useBack(actor ? profilePath(actor) : FRIENDS_PATH, actor ? 'Profile' : 'Friends')
  return (
    <Screen name="profile" labelledBy={titleId}>
      <ScreenHeader back={back} title="Not found" titleId={titleId} />
      <ScreenBody>
        <Empty icon={<Icons.alert size={22} />} title="This page doesn’t exist">
          Go back to the profile to see their trackers, check-ins and badges.
        </Empty>
      </ScreenBody>
    </Screen>
  )
}

/** Still being looked up, not on the network ('offline'), an account nobody has ('missing'), or nothing answered ('failed'). */
function Missing({ actor, status, retry }) {
  const titleId = useId()
  const signedOut = useSignedOut()
  const appBack = useBack(FRIENDS_PATH, 'Friends')
  const publicBack = usePublicBack(null)
  const back = signedOut ? publicBack : appBack
  const online = useOnline()
  const who = actor ? `@${String(actor).replace(/^@/, '')}` : 'This account'
  const resolving = status === 'resolving'
  const title = resolving || status === 'failed' ? who : 'Can’t find this account'
  useDocumentTitle(signedOut ? `${title} · ${APP_NAME}` : null)
  return (
    <Screen name="profile" labelledBy={titleId}>
      <ScreenHeader back={back} title={title} titleId={titleId} />
      <ScreenBody>
        {resolving ? (
          <Loading label="Finding the account">
            <SkeletonText lines={3} />
          </Loading>
        ) : status === 'failed' ? (
          <MissingRecord why="failed" title="This profile didn’t load" onRetry={retry} />
        ) : (
          <Empty icon={<Icons.people size={22} />} title={`${who} can’t be found`} live>
            {online === false ? 'Finding someone needs a connection. Try again once you’re back online.' : 'The handle may have changed, or the account may be gone.'}
          </Empty>
        )}
      </ScreenBody>
    </Screen>
  )
}

/* ==========================================================================
   How much an empty answer means
   ========================================================================== */

/**
 * 'dark' (no AppView), 'offline', 'unknown' (an AppView that hasn't answered
 * with anything yet: its empty tables prove nothing) or 'live'. `found` is
 * this page's own proof (any count, row or level it read).
 */
function useAvState(found) {
  const av = useFriendsAppView()
  const online = useOnline()
  useEffect(() => {
    if (found) markAppViewLive()
  }, [found])
  if (av.state === 'dark') return 'dark'
  if (av.live || found) return 'live'
  return online === false ? 'offline' : 'unknown'
}

/**
 * An empty tab or list in the words its state allows. `words` holds a
 * `{ title, text }` per state: dark, offline, unknown, live. `failed`
 * (`{ title, retry, busy }`) is a read that came back with an error:
 * online, it says so with Try again (which stays, busy, while it reads
 * again); offline, the offline words.
 */
function StateEmpty({ icon, avState, words, failed = null }) {
  const online = useOnline()
  // A retry that brings content takes this button away: focus goes to <main>.
  const wrap = useRetryFocus()
  if (failed && online !== false) {
    return (
      <Empty
        icon={<Icons.alert size={22} />}
        title={failed.title}
        live
        action={
          <Button variant="secondary" size="sm" onClick={wrap(failed.retry)} busy={!!failed.busy} busyLabel="Loading">
            Try again
          </Button>
        }
      >
        The social feed didn’t answer just now.
      </Empty>
    )
  }
  const state = failed ? 'offline' : avState
  const w = words[state] || words.live
  return (
    <Empty icon={state === 'offline' ? <Icons.offline size={22} /> : icon} title={w.title} live={state === 'offline'}>
      {w.text}
    </Empty>
  )
}

const OFFLINE = (what) => ({ title: 'You’re offline', text: `${what} load when you’re back online.` })
const HEDGE = 'The social feed may still be coming online.'

/**
 * Unblock someone from their profile (the banner's Unblock or More's), said
 * in a toast with Undo as Blocked accounts in Settings says it. The profile
 * comes back under the toast. `on.done` runs as the store has the unblock,
 * `on.undo` as Undo blocks them again (the page moves focus for each).
 */
function unblockWithUndo(viewerDid, person, on = {}) {
  const words = blueskyHas('block', person.did) ? stillOnBluesky('block', personWords(person)) : `Unblocked ${personWords(person)}.`
  const done = unblockAccount(viewerDid, person.did)
  done?.catch?.(() => pushToast('Couldn’t unblock. Try again.', 'error'))
  on.done?.()
  pushToast(words, 'info', 6000, {
    label: 'Undo',
    onAction: () => {
      on.undo?.()
      blockUser(person.did)?.catch?.(() => pushToast('Couldn’t block again. Try again.', 'error'))
    },
  })
}

// Focus is nowhere useful: on <body>, on <main> (where a toast that went
// hands it), gone from the page, or in a toast on its way out.
function focusLost() {
  const at = document.activeElement
  return !at || at === document.body || at.id === 'main' || !at.isConnected || !!at.closest?.('[data-toast-region]')
}

/**
 * A blocked pair's page: yours to undo, or theirs (they blocked you), which
 * says only that it isn't there. `on` ({ done, undo }) hears the unblock and
 * its Undo (the button goes with the banner: the page moves focus on);
 * `unblockRef` reaches the button (focus comes back to it after Undo).
 */
function BlockedState({ did, p, theyBlocked, down = false, on, unblockRef }) {
  const { session } = useAuth()
  // A moderator stopped showing the account (D-59): the same for everyone.
  if (down) return <TakenDown noun="profile" target={{ type: 'account', did, handle: p.handle, name: p.effective.displayName || undefined }} stopped />
  if (theyBlocked) {
    return (
      <Empty icon={<Icons.block size={22} />} title="This profile isn’t available" live>
        You and this account can’t see each other’s trackers, check-ins or replies here.
      </Empty>
    )
  }
  return (
    <Empty
      icon={<Icons.block size={22} />}
      title={`You blocked ${personWords({ handle: p.handle, name: p.effective.displayName || undefined })}`}
      action={
        <Button ref={unblockRef} variant="secondary" size="sm" onClick={() => unblockWithUndo(session?.did || null, { did, handle: p.handle, name: p.effective.displayName || undefined }, on)}>
          Unblock
        </Button>
      }
    >
      You won’t see each other’s check-ins, likes or replies here.
    </Empty>
  )
}

/** "a, b or c". */
const orWords = (w) => (w.length > 2 ? `${w.slice(0, -1).join(', ')} or ${w.at(-1)}` : w.join(' or '))

/* ==========================================================================
   Pieces
   ========================================================================== */

// A tab switch remounts the page when it moves between /profile/:actor and
// /profile/:actor/:tab (two routes), so the segment that had focus is gone.
// A press here hands focus to the new current segment once it mounts.
//
// Signed out a press replaces the page instead of pushing it, with its
// location state: a pushed profile still pops to where it came from, and
// the visit's first page stays the first (the replace's fresh key would read
// as pushed, so it carries FIRST_OF_VISIT). Signed in it pushes, as before.
let armedAt = 0
const TabLink = forwardRef(function TabLink({ onClick, ...props }, ref) {
  const location = useLocation()
  const signedOut = useSignedOut()
  const view = signedOut ? { replace: true, state: isPushed(location) ? location.state : { ...location.state, ...FIRST_OF_VISIT } } : null
  return (
    <Link
      ref={ref}
      preventScrollReset
      {...view}
      {...props}
      onClick={(e) => {
        onClick?.(e)
        if (!modified(e)) armedAt = Date.now()
      }}
    />
  )
})

function ProfileTabs({ actor, tab }) {
  const box = useRef(null)
  useEffect(() => {
    if (!armedAt) return
    const fresh = Date.now() - armedAt < 5000
    armedAt = 0
    if (fresh) box.current?.querySelector('[aria-current="page"]')?.focus({ preventScroll: true })
  }, [tab])
  const items = PROFILE_TABS.map((t) => ({ ...t, href: profilePath(actor, t.value === 'trackers' ? undefined : t.value) }))
  return (
    <div ref={box} className={s.tabs}>
      <Segmented kind="nav" label="Profile" items={items} value={tab} linkAs={TabLink} />
    </div>
  )
}

function Head({ did, actor, p, titleId, level, levelLoading = false, iBlocked = false, streak, mod, desktop, avState, hidden = false, away = false, actionsRef, unblockOn }) {
  const { session } = useAuth()
  const signedOut = useSignedOut()
  useTrackers() // the follow the counts are checked against
  const appBack = useBack(FRIENDS_PATH, 'Friends')
  // Signed out there is no Friends: the profile is the root of a shared link.
  const publicBack = usePublicBack(null)
  const back = signedOut ? publicBack : appBack
  const displayName = p.effective.displayName || ''
  const handle = p.handle
  const name = displayName || (handle ? `@${handle}` : 'An account')
  // The words a sentence uses for them: their name or handle, else
  // personWords' "this account" (never the placeholder above, mid-sentence).
  const person = { did, handle, name: displayName || undefined }
  const sayName = displayName || (handle ? `@${handle}` : undefined)
  // A count prints only once the AppView has shown it answers (data-map §3.1),
  // and never a 0 followers beside your own follow of them. Each counts what
  // the list it opens shows: neither lists anyone blocked either way (as
  // You's own do, hooks/useYouFollows).
  const exclude = useChallengeBlocks(session?.did || null)
  const blockedIn = (dids) => (dids || []).filter((d) => exclude.has(d)).length
  const followerCount = Math.max(0, p.followerCount - blockedIn(p.followerDids))
  const followingCount = Math.max(0, p.followingCount - blockedIn(p.followingDids))
  const live = avState === 'live'
  const followersKnown = live && p.countsKnown.followers && !(isFollowing(did) && followerCount === 0)
  const followers = countWords(followerCount, followersKnown, 'followers')
  const following = countWords(followingCount, live && p.countsKnown.following, 'following')
  const chip = levelChip(level)
  const streakText = streakWords(streak)
  const bluesky = { label: 'Open on Bluesky', icon: <Icons.globe size={18} />, onSelect: () => window.open(`https://bsky.app/profile/${encodeURIComponent(handle || did)}`, '_blank', 'noopener') }
  // Signed out, Report, Block and Invite need an account: Open on Bluesky is all that's left.
  const report = signedOut ? null : reportItem({ type: 'account', did, handle, name: displayName || undefined }, session?.did || null, `Report ${personWords(person)}`)
  // A moderator's (D-59): keep them off feeds, stop showing them, or undo it.
  const staff = useModerator()
  const staffItems = signedOut ? [] : moderatorItems(staff, { type: 'account', did, handle, name: displayName || undefined })
  // What stands against the account, for a moderator: said here only while
  // the page is still open (kept off feeds); stopped, the page below says it.
  const standing = staff.index.accounts.get(did)?.action === 'limit' ? 'limit' : null
  const items = signedOut
    ? [bluesky]
    : [
        ...(report ? [report] : []),
        iBlocked
          ? { label: `Unblock ${personWords(person)}`, icon: <Icons.block size={18} />, onSelect: () => unblockWithUndo(session?.did || null, person, unblockOn) }
          : { label: `Block ${personWords(person)}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person) },
        ...(!hidden
          ? [
              {
                label: 'Invite to a challenge',
                icon: <Icons.trophy size={18} />,
                // The new challenge's invite step reads this list (location.state.invite).
                onSelect: () => go(NEW_CHALLENGE_PATH, { state: { invite: [{ did, handle: handle || undefined, displayName: displayName || undefined, avatar: p.effective.bskyAvatarUrl || undefined }] } }),
              },
            ]
          : []),
        ...staffItems,
        { ...bluesky, separated: true },
      ]
  // The button's name says every choice behind it.
  const menuLabel = signedOut
    ? `More for ${personWords(person)}: open on Bluesky`
    : `More for ${personWords(person)}: ${orWords([report && 'report', iBlocked ? 'unblock' : 'block', !hidden && 'invite to a challenge', staffItems.length && 'moderate', 'open on Bluesky'].filter(Boolean))}`
  const share = () => shareLink({ url: profileLink({ did, handle, name: displayName || undefined }, session), title: displayName || (handle ? `@${handle}` : 'A profile') }, 'Profile link')
  const naming = p.loading && !displayName && !handle
  return (
    <header className={s.head}>
      <div className={s.backRow}>
        {back && (
          <BackLink href={back.href} linkAs={Link} onClick={back.onClick} state={back.state} plain={back.plain} link={!!back.link}>
            {back.label}
          </BackLink>
        )}
        <span className={s.backTools}>
          {!desktop && <SyncStatus layout="phone" />}
          {/* Signed out there is no Follow, so Share moves up beside More. */}
          {signedOut && !hidden && <IconButton label="Share profile" icon={<Icons.share size={20} />} variant="bare" onClick={share} />}
          <Menu label={menuLabel} items={items} />
        </span>
      </div>
      <div className={s.who}>
        <Avatar name={displayName || handle || ''} src={p.avatarUrl || undefined} size={76} />
        <h1 id={titleId} className={s.name}>
          {naming ? (
            <>
              <span className="sr">Loading the profile</span>
              <Skeleton width={180} height={28} />
            </>
          ) : (
            <>
              {name}
              {/* The supporter badge (D-47): a mark after the name, which a press explains. */}
              {p.supporter && !hidden && <SupporterBadge name={name} inline />}
            </>
          )}
        </h1>
        {/* The handle comes with the profile read: until it lands its place waits, never the DID. */}
        {handle ? <p className={s.handle}>@{handle}</p> : p.loading ? <Skeleton width={150} height={14} className={s.handleSkeleton} /> : p.nameless ? null : <p className={s.handle}>{did}</p>}
        {/* Only a moderator reads this: what stands on the account (D-59). */}
        {standing && (
          <p className={s.standing}>
            <Icons.eyeOff size={16} />
            {standingWords(standing)}
          </p>
        )}
        {p.effective.description && !hidden && <p className={s.bio}>{p.effective.description}</p>}
        {!hidden && !away && (
          // Two groups that wrap whole (the chips, then the counts), so a
          // phone never leaves "180 following" alone on a line.
          <div className={s.meta}>
            {(chip || levelLoading || streakText) && (
              <span className={s.chips}>
                {/* The level's place while it reads, a "Level 14 · Dedicated" wide, so the counts barely move when it lands. */}
                {levelLoading && <Skeleton width={128} height={28} radius={14} />}
                {chip && (
                  <Chip tone="neutral" size="sm" className={s.levelChip}>
                    {chip}
                  </Chip>
                )}
                {streakText && (
                  <Chip tone="neutral" size="sm" className={s.levelChip}>
                    {streakText}
                  </Chip>
                )}
              </span>
            )}
            <span className={s.counts}>
              <Link to={profilePath(actor, 'followers')} className={s.count}>
                {followers.figure && <strong>{followers.figure}</strong>} {followers.noun}
              </Link>
              <Link to={profilePath(actor, 'following')} className={s.count}>
                {following.figure && <strong>{following.figure}</strong>} {following.noun}
              </Link>
            </span>
          </div>
        )}
        {!hidden && !signedOut && (
          <div ref={actionsRef} className={s.actions}>
            <FollowButton did={did} name={sayName} full size="md" />
            <IconButton label="Share profile" icon={<Icons.share size={20} />} size="md" className={s.share} onClick={share} />
          </div>
        )}
      </div>
    </header>
  )
}

/* ==========================================================================
   The tabs
   ========================================================================== */

function TrackersTab({ did, p, now, who, avState, held = false, waiting = false, blockFailed = false, blockBusy = false, retry }) {
  const { session } = useAuth()
  // Signed out a tile has no Track this too (PublicTiles) and no More.
  const signedOut = useSignedOut()
  const { trackers } = useTrackers()
  const week = usePeopleWeek(did, { now, active: !p.blocked && !held })
  const staff = useModerator()
  const copies = useMemo(() => {
    const m = new Map()
    for (const t of trackers || []) if (t.value?.source?.uri && !m.has(t.value.source.uri)) m.set(t.value.source.uri, t)
    return m
  }, [trackers])
  // A list's quote is its latest note, this week or not: the newest page of
  // their activity carries it when the week has none.
  const recent = useMemo(() => entriesFromItems(p.feed), [p.feed])
  const headId = useId()
  // The tile whose sheet is open, by its tracker's uri.
  const [detail, setDetail] = useState(null)
  const detailRow = detail ? p.publicTrackers.find((row) => row.uri === detail) || null : null
  if (!blockFailed && (held || waiting || (p.loading && !p.publicTrackers.length && !p.failed.trackers) || (p.publicTrackers.length && week.loading))) {
    return (
      // The tiles' own grid (PublicTiles' Board), so nothing reflows when they land.
      <Loading label="Loading their trackers">
        <Board as="div" min={200} className={`${s.board} ${s.tileSkeletons}${signedOut ? ` ${s.tileSkeletonsBare}` : ''}`}>
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} radius={24} height="var(--tile-skeleton-h)" />
          ))}
        </Board>
      </Loading>
    )
  }
  if (blockFailed || !p.publicTrackers.length) {
    return (
      <StateEmpty
        icon={<Icons.globe size={22} />}
        avState={avState}
        failed={blockFailed || p.failed.trackers ? { title: 'Couldn’t load their trackers', retry, busy: p.loading || blockBusy } : null}
        words={{
          dark: {
            title: 'Their trackers are coming online',
            text: signedOut ? 'Public trackers show here once the social feed is switched on.' : 'Public trackers show here once the social feed is switched on, each one ready to track too.',
          },
          offline: OFFLINE('Their public trackers'),
          unknown: { title: 'No public trackers to show', text: HEDGE },
          live: { title: 'No public trackers yet', text: who ? `When ${who} makes a tracker public, it shows here.` : 'When they make a tracker public, it shows here.' },
        }}
      />
    )
  }
  // Two of their trackers with one name still read apart ("Run (2)").
  // A moderator's own hides leave the tab as they are done (D-59).
  const rows = trackersShown(p.publicTrackers, staff.index, { feed: false })
  const names = tileNames(rows)
  const tiles = rows.map((row, i) => {
    const entries = row.kind === 'list' ? [...(week.byTracker[row.uri] || []), ...(recent[row.uri] || [])] : week.byTracker[row.uri] || []
    const tile = trackerTile(row, entries, now, { partial: week.partial })
    // Report a tracker from its tile's More menu (never your own; signed out, none).
    const report = signedOut
      ? null
      : reportItem(
          { type: 'tracker', uri: row.uri, did, collection: splitAtUri(row.uri)?.collection || undefined, handle: p.handle || undefined, name: p.effective.displayName || undefined, label: tile.title },
          session?.did || null,
          'Report this tracker',
        )
    // A moderator can hide it from here (D-59); the account's own controls are in the head's menu.
    const staffItems = signedOut
      ? []
      : moderatorItems(staff, { type: 'tracker', uri: row.uri, did, handle: p.handle || undefined, name: p.effective.displayName || undefined, label: tile.title }, { account: false })
    const menuItems = [report, ...staffItems].filter(Boolean)
    const menu = menuItems.length ? <Menu label={`More: ${[report && 'report', staffItems.length && 'hide'].filter(Boolean).join(' or ')} ${names[i]}`} items={menuItems} /> : undefined
    // The button over the tile is named with its figure, as Discover's is with
    // its kind; a description or a quoted note is too long to be a name.
    const said = tile.value != null ? tileLabel({ ...tile, title: names[i] }) : names[i]
    return { row, tile, copy: copies.get(row.uri) || null, menu, name: names[i], onSelect: () => setDetail(row.uri), linkLabel: `${said}. See what it tracks` }
  })
  return (
    <section aria-labelledby={headId}>
      <h2 id={headId} className="sr">
        Public trackers
      </h2>
      <PublicTiles labelledBy={headId} tiles={tiles} />
      {/* Whose it is goes unsaid: this is their profile. */}
      <DiscoverSheet row={detailRow} copy={detailRow ? copies.get(detailRow.uri) || null : null} showOwner={false} onClose={() => setDetail(null)} />
    </section>
  )
}

function CheckinsTab({ did, p, now, desktop, mod, avState, held = false, waiting = false, blockFailed = false, blockBusy = false, retry }) {
  const { session } = useAuth()
  // Signed out a card has no block menu (and the card reads only: FriendCard).
  const signedOut = useSignedOut()
  const online = useOnline()
  const viewer = session?.did || null
  const { graph } = useTrackers()
  const own = useOwnGraph('follow')
  const headId = useId()
  const [edge, setEdge] = useState(null)
  const [busy, setBusy] = useState(false)
  const [open, setOpen] = useState(() => new Set())
  const [counts, setCounts] = useState({})
  const needsEdge = p.feed.some((i) => i.engagement === 'following' || i.engagement === 'mutuals')
  // A card keeps the lead it was first shown with as Show older pages in.
  const leads = useRef(new Set())
  useEffect(() => {
    if (!needsEdge || !viewer || viewer === did) return undefined
    let alive = true
    loadRelationship(viewer, did).then((r) => alive && setEdge(r?.ownerFollowsViewer ?? null))
    return () => {
      alive = false
    }
  }, [needsEdge, viewer, did])
  // Their cards name the check-in they were answered in, off their PDS.
  const occurrenceOf = useFriendsOccurrences(p.feed, { viewerDid: viewer })
  const staffIndex = useModerator().index
  const cards = useMemo(
    () =>
      // A moderator's own hides leave the tab as they are done (D-59).
      clusterItems(itemsShown(p.feed, staffIndex, { feed: false, viewerDid: viewer }).map(decorateAppItem), { leads: leads.current, occurrenceOf })
        .filter((c) => cardWords(c, now).shown)
        .map((c) => ({ ...c, gate: cardGate(c, { viewerDid: viewer, follows: isFollowing, edge, own }) })),
    // graph re-runs the local half of the gate
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [p.feed, viewer, edge, graph, own, occurrenceOf, staffIndex],
  )
  useEffect(() => {
    for (const c of cards) if (c.lead?.uri) leads.current.add(c.lead.uri)
  }, [cards])
  const toggle = (id) =>
    setOpen((prev) => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  const loadOlder = async () => {
    setBusy(true)
    try {
      await p.loadOlder()
    } finally {
      setBusy(false)
    }
  }
  // How many Show older brought, said; focus to the first of them when the button goes.
  const older = useOlder({ count: cards.length, loading: busy, load: loadOlder })
  if (!blockFailed && (held || waiting || (p.loading && !p.feed.length && !p.failed.feed))) {
    // The feed's own card shapes, as Friends draws them.
    return <FeedSkeleton label="Loading their check-ins" />
  }
  if (blockFailed || !cards.length) {
    return (
      <StateEmpty
        icon={<Icons.people size={22} />}
        avState={avState}
        failed={blockFailed || (p.failed.feed && !p.feed.length) ? { title: 'Couldn’t load their check-ins', retry, busy: p.loading || blockBusy } : null}
        words={{
          dark: { title: 'Their check-ins are coming online', text: 'Public check-ins show here once the social feed is switched on.' },
          offline: OFFLINE('Their public check-ins'),
          unknown: { title: 'No public check-ins to show', text: HEDGE },
          live: { title: 'No public check-ins yet', text: 'What they share in public shows here.' },
        }}
      />
    )
  }
  return (
    <section aria-labelledby={headId} className={s.feedTab}>
      <h2 id={headId} className="sr">
        Check-ins
      </h2>
      <ul ref={older.listRef} role="list" className={s.feed}>
        {cards.map((c) => (
          <li key={c.id}>
            <FriendCard
              card={c}
              viewerDid={viewer}
              now={now}
              layout={desktop ? 'desktop' : 'phone'}
              headingLevel={3}
              expanded={open.has(c.id)}
              onToggleThread={toggle}
              threadCount={counts[c.id]}
              onThreadCount={(n) => setCounts((m) => (m[c.id] === n ? m : { ...m, [c.id]: n }))}
              mod={signedOut ? null : mod}
              metaInHeading
            />
          </li>
        ))}
      </ul>
      {p.feedMore && (
        <div className={s.more}>
          {/* A page that didn't come back says so here, and the same button tries it again (online: offline it can only fail). */}
          <p id={`${headId}-older`} className={s.moreNote} role="status">
            {(p.olderFailed || online === false) && (
              <>
                {online === false ? <Icons.offline size={16} /> : <Icons.alert size={16} />}
                <span>{online === false ? 'Older check-ins need a connection.' : 'Couldn’t load older check-ins.'}</span>
              </>
            )}
          </p>
          <Button
            variant="secondary"
            size="sm"
            busy={busy}
            busyLabel="Loading older check-ins"
            aria-disabled={online === false || undefined}
            aria-describedby={online === false ? `${headId}-older` : undefined}
            onClick={online === false ? undefined : older.load}
          >
            {p.olderFailed && online !== false ? 'Try again' : 'Show older'}
          </Button>
        </div>
      )}
      <span role="status" className="sr">
        {older.said.text && <span key={older.said.n}>{older.said.text}</span>}
      </span>
    </section>
  )
}

function BadgesTab({ lv, who, avState, held = false, waiting = false, blockFailed = false, blockBusy = false, retry }) {
  const level = lv.level
  if (!blockFailed && (held || waiting || lv.loading)) {
    return (
      <Loading label="Loading their level">
        <SkeletonText lines={3} />
      </Loading>
    )
  }
  if (blockFailed || lv.failed || avState !== 'live' || !level) {
    return (
      <StateEmpty
        icon={<Icons.star size={22} />}
        avState={avState}
        failed={blockFailed || lv.failed ? { title: 'Couldn’t load their level', retry, busy: lv.retrying || blockBusy } : null}
        words={{
          dark: { title: 'Levels and badges are coming online', text: 'A level and the badge someone wears show here once the social feed is switched on.' },
          offline: OFFLINE('Their level and badge'),
          unknown: { title: 'No level to show yet', text: 'Levels may still be coming online.' },
          live: { title: 'No level yet', text: who ? `${who} hasn’t earned a level from public activity yet.` : 'They haven’t earned a level from public activity yet.' },
        }}
      />
    )
  }
  const l = levelingFromXp(level.xp)
  const w = levelWords(l)
  const badge = wornBadge(level.equippedBadge)
  return (
    <div className={s.badges}>
      <LevelCard level={l.level} title={l.title} xpToNext={w.left || undefined} nextLevel={w.left ? l.level + 1 : undefined} progress={w.pct / 100} note="From their public activity" />
      <Section title="The badge they wear" headingLevel={2}>
        {badge ? (
          <List label="Badge">
            <ListRow title={badge.name} subtitle={badge.how} leading={<BadgeIcon id={badge.id} size={44} />} />
          </List>
        ) : (
          <p className={s.quiet}>{who ? `${who} hasn’t chosen a badge to wear.` : 'They haven’t chosen a badge to wear.'}</p>
        )}
      </Section>
    </div>
  )
}

/**
 * Someone with nothing of this app's in their repo (D-56): that they aren't
 * here yet, what a follow does meanwhile, and your invite link to send them
 * (the share sheet, else the clipboard). Signed out there is nobody to
 * invite as.
 */
function NotHereState({ who }) {
  const { session } = useAuth()
  const signedOut = useSignedOut()
  const w = notHereWords({ who, app: APP_NAME, signedOut })
  const invite = () => shareLink({ url: inviteLink(session), title: 'Track with me', text: 'Track habits and goals with me.' }, 'Invite link')
  return (
    <Empty
      icon={<Icons.people size={22} />}
      title={w.title}
      live
      action={
        signedOut ? undefined : (
          <Button variant="secondary" size="sm" onClick={invite}>
            {w.invite}
          </Button>
        )
      }
    >
      {w.text}
    </Empty>
  )
}

/* ==========================================================================
   The profile
   ========================================================================== */

function ProfileView({ did, actor, tab, hint }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  const now = useMinute()
  const { session } = useAuth()
  const p = useUserProfile(did, { actor: hint })
  // Someone who blocked you shows only that the profile isn't there, and
  // nothing of theirs is read until the block read can say. Until the store
  // has loaded your own blocks, the AppView's row of yours counts too.
  const own = useOwnGraph('block', { fresh: true })
  // And an account a moderator stopped showing reads the same way (D-59).
  const by = withTaken(useBlockedBy(session?.did || null, did), useModerated({ viewerDid: session?.did || null, did }))
  const iBlocked = p.blocked || (own !== 'known' && by.iBlocked)
  const theyBlocked = !iBlocked && by.blocked
  const down = !iBlocked && !theyBlocked && by.down
  const hidden = iBlocked || theyBlocked || down
  const open = by.known && !hidden
  const lv = useUserLevel(open ? did : null)
  const level = lv.level
  const streak = usePeopleStreak(did, { active: open })
  const mod = useModeration()
  const found = p.followerCount > 0 || p.followingCount > 0 || p.feed.length > 0 || p.publicTrackers.length > 0 || Number(level?.xp) > 0
  const avState = useAvState(found)
  // An account a moderator stopped showing has no name or face here, for
  // anyone but a moderator, who has to know whose it is to undo it.
  const staff = useModerator({ load: false })
  const nameless = down && !staff.moderator
  const displayName = nameless ? '' : p.effective.displayName || ''
  // Who a sentence names: their first name, else their handle, else nobody
  // (the sentence then says "they").
  const who = displayName ? displayName.split(' ')[0] : p.handle && !nameless ? `@${p.handle}` : ''
  // Signed out the tab names the page as its h1 does (Head), once it can.
  const h1 = displayName || (p.handle && !nameless ? `@${p.handle}` : p.loading && !nameless ? '' : 'An account')
  const signedOut = useSignedOut()
  useDocumentTitle(signedOut && h1 ? `${h1} · ${APP_NAME}` : null)

  // The block read pending holds the tabs; failed, they say so (Try again reads it all again).
  const held = !by.known && !by.failed
  const blockFailed = !by.known && by.failed
  // Try again after a failed block read stays busy while it reads again.
  const blockBusy = blockFailed && by.busy
  const retry = () => {
    if (!by.known) by.retry()
    if (lv.failed) lv.retry()
    p.retry()
  }
  // Not here yet (D-56): their host says nothing of this app's is in their
  // repo, and nothing of theirs was found. Until it has said (2.5 s at most),
  // a tab with nothing to show waits rather than say so first.
  const nothing = !p.publicTrackers.length && !p.feed.length && !p.customProfile
  const away = !hidden && notHere({ here: p.here, trackers: p.publicTrackers.length, checkins: p.feed.length, custom: !!p.customProfile })
  const waiting = !p.hereAsked && nothing
  const tabProps = { avState, held, waiting, blockFailed, blockBusy, retry }
  // The banner's Unblock goes with the banner: once the profile is back,
  // focus moves to Follow (else <main>); after Undo, back to the banner's
  // Unblock. Either only if nothing else has taken it (More's menu gives it
  // back to More).
  const actionsRef = useRef(null)
  const unblockRef = useRef(null)
  const [refocus, setRefocus] = useState(null) // 'follow' | 'unblock'
  useEffect(() => {
    if (!refocus || (refocus === 'follow') === hidden) return
    setRefocus(null)
    if (!focusLost()) return
    const to = refocus === 'follow' ? actionsRef.current?.querySelector('button') : unblockRef.current
    ;(to || document.getElementById('main'))?.focus({ preventScroll: true })
  }, [refocus, hidden])
  const unblockOn = { done: () => setRefocus('follow'), undo: () => setRefocus('unblock') }
  let content
  if (hidden) content = <BlockedState did={did} p={p} theyBlocked={theyBlocked} down={down} on={unblockOn} unblockRef={unblockRef} />
  else if (away) content = <NotHereState who={who} />
  else if (tab === 'check-ins') content = <CheckinsTab did={did} p={p} now={now} desktop={desktop} mod={mod} {...tabProps} />
  else if (tab === 'badges') content = <BadgesTab lv={lv} who={who} {...tabProps} />
  else content = <TrackersTab did={did} p={p} now={now} who={who} {...tabProps} />

  return (
    <Screen name="profile" labelledBy={titleId}>
      <div className={s.page}>
        <Head
          did={did}
          actor={actor}
          p={nameless ? { ...p, handle: null, avatarUrl: null, loading: false, nameless: true, effective: { ...p.effective, displayName: '', description: '' } } : p}
          titleId={titleId}
          level={open ? level : null}
          // The chip's place holds while the block read is on its way too.
          levelLoading={held || (open && lv.loading)}
          iBlocked={iBlocked}
          streak={open ? streak : null}
          mod={mod}
          desktop={desktop}
          avState={avState}
          hidden={hidden}
          away={away}
          actionsRef={actionsRef}
          unblockOn={unblockOn}
        />
        {!hidden && !away && <ProfileTabs actor={actor} tab={tab} />}
        <ScreenBody className={s.body}>{content}</ScreenBody>
      </div>
      {mod.dialogs}
    </Screen>
  )
}

/* ==========================================================================
   Followers and following
   ========================================================================== */

function PeopleList({ did, actor, tab, hint }) {
  const titleId = useId()
  const { session } = useAuth()
  // Signed out the rows have no Follow. Back already goes to the profile, a public page.
  const signedOut = useSignedOut()
  const { graph } = useTrackers()
  const viewer = session?.did || null
  const mine = !!viewer && did === viewer
  const p = useUserProfile(did, { actor: hint, askHere: false })
  const known = p.effective.displayName || (p.handle ? `@${p.handle}` : '')
  // A sentence names them, else says "this account" (personWords' words).
  const sayName = known || 'this account'
  const back = useBack(mine ? YOU_PATH : profilePath(actor), mine ? 'You' : known || 'Profile')
  // Everyone a blocked pair shouldn't see of each other: your blocks, and
  // (once the AppView answers) theirs, and yours by the AppView until the
  // store has loaded its own.
  const exclude = useChallengeBlocks(viewer)
  const own = useOwnGraph('block', { fresh: true })
  const by = withTaken(useBlockedBy(mine ? null : viewer, did), useModerated({ viewerDid: viewer, did: mine ? null : did }))
  // Either side of a block, their lists aren't shown (their profile says why).
  const iBlocked = !mine && (p.blocked || (own !== 'known' && by.iBlocked))
  const theyBlocked = !mine && !iBlocked && by.blocked
  // Nor an account's a moderator stopped showing (D-59).
  const down = !mine && !iBlocked && !theyBlocked && by.down
  // Their lists wait for the block read, as their profile does: still out,
  // the list stays loading; failed, it says so (Try again reads it again).
  const blockHeld = !mine && !iBlocked && !by.known && !by.failed
  const blockFailed = !mine && !iBlocked && !by.known && !!by.failed
  // Your own following list is your follow records: it reads offline and at
  // once. It keeps everyone it showed for the visit, so unfollowing someone
  // flips their button to Follow instead of pulling the row (and the focus)
  // out from under you.
  const ownFollowing = tab === 'following' && mine
  const live = ownFollowing ? graph.follows : tab === 'following' ? p.followingDids : p.followerDids
  const shown = useRef([])
  for (const d of live) if (!shown.current.includes(d)) shown.current.push(d)
  const all = ownFollowing ? shown.current : live
  // Nobody either side of a block is listed (blocking means no follow).
  const dids = all.filter((d) => !exclude.has(d))
  const rows = useProfiles(dids)
  const title = tab === 'following' ? 'Following' : 'Followers'
  // The tab says whose list it is, as the line under the h1 does: "Followers · Mira Okafor · Ethogram".
  useDocumentTitle(signedOut ? [title, known, APP_NAME].filter(Boolean).join(' · ') : null)
  const avState = useAvState(p.followerDids.length > 0 || p.followingDids.length > 0)

  const failedTitle = tab === 'followers' ? (mine ? 'Couldn’t load your followers' : 'Couldn’t load their followers') : 'Couldn’t load who they follow'

  // The banner's Unblock goes with the banner: focus waits on <main> for the
  // list; after Undo it goes back to the banner's Unblock.
  const unblockRef = useRef(null)
  const [refocus, setRefocus] = useState(null) // 'list' | 'unblock'
  useEffect(() => {
    if (!refocus || (refocus === 'list') === iBlocked) return
    setRefocus(null)
    if (!focusLost()) return
    ;((refocus === 'unblock' && unblockRef.current) || document.getElementById('main'))?.focus({ preventScroll: true })
  }, [refocus, iBlocked])

  let content
  if (iBlocked || theyBlocked || down) {
    content = <BlockedState did={did} p={p} theyBlocked={theyBlocked} down={down} on={{ done: () => setRefocus('list'), undo: () => setRefocus('unblock') }} unblockRef={unblockRef} />
  } else if (blockFailed || (!blockHeld && !ownFollowing && (avState !== 'live' || p.failed.people) && !dids.length && (!p.loading || p.failed.people))) {
    content = (
      <StateEmpty
        icon={<Icons.people size={22} />}
        avState={avState}
        failed={
          blockFailed
            ? { title: failedTitle, retry: by.retry, busy: !!by.busy }
            : p.failed.people
              ? { title: failedTitle, retry: p.retry, busy: p.loading }
              : null
        }
        words={{
          dark:
            tab === 'followers'
              ? { title: mine ? 'Your followers are coming online' : 'Followers are coming online', text: 'Who follows whom shows here once the social feed is switched on.' }
              : { title: 'Who they follow is coming online', text: 'Who follows whom shows here once the social feed is switched on.' },
          offline: { title: 'You’re offline', text: 'This list loads when you’re back online.' },
          unknown: { title: 'No one to show yet', text: HEDGE },
        }}
      />
    )
  } else if (blockHeld || (p.loading && !dids.length)) {
    content = (
      <Loading label={`Loading ${title.toLowerCase()}`}>
        <SkeletonRow />
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  } else if (!dids.length) {
    content = (
      <Empty icon={<Icons.people size={22} />} title={tab === 'followers' ? 'No followers yet' : 'Not following anyone yet'}>
        {tab === 'followers' ? (mine ? 'When people follow you, they show here.' : `When people follow ${sayName}, they show here.`) : mine ? 'People you follow show here.' : `People ${sayName} follows show here.`}
      </Empty>
    )
  } else {
    content = (
      <List label={title}>
        {dids.map((d, i) => {
          const me = d === viewer
          // Your own row names you even when Bluesky has no profile for you.
          const r = me ? { did: d, ...rows[i], displayName: rows[i]?.displayName || session?.displayName || '', handle: rows[i]?.handle || session?.handle || '' } : rows[i] || { did: d }
          const named = r.displayName || (r.handle ? `@${r.handle}` : '')
          // With no name to show, the DID tells one account from the next.
          const sub = r.displayName && r.handle ? `@${r.handle}` : !r.handle ? d : undefined
          return (
            <ListRow
              key={d}
              title={named || 'An account'}
              subtitle={sub}
              leading={<Avatar name={r.displayName || r.handle || ''} src={r.avatar || undefined} size={40} />}
              href={me ? YOU_PATH : profilePath(d)}
              linkAs={Link}
              chevron={false}
              trailing={me || signedOut ? undefined : <FollowButton did={d} name={named || undefined} size="sm" variant="secondary" />}
            />
          )
        })}
      </List>
    )
  }

  return (
    <Screen name="profile" labelledBy={titleId}>
      <ScreenHeader back={back} title={title} description={mine || !known ? undefined : known} titleId={titleId} />
      <ScreenBody className={s.listBody}>
        <div className={s.narrow}>{content}</div>
      </ScreenBody>
    </Screen>
  )
}
