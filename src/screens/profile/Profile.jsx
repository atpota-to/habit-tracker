// Someone's profile (plan P5.2; spec §6; artboard D15) at the kept
// /profile/:actor and /profile/:actor/:tab, where `:actor` is a DID or a
// handle.
//
// The head: back to Friends, More (report, block, open on Bluesky), their
// avatar, name, handle and bio (their custom profile wins field by field
// over Bluesky's, utils/profile.js), their level chip, their streak only if
// they chose to show it (D-10, D-16), followers and following (each a list
// of its own), Follow and Share. Then Trackers | Check-ins | Badges: their
// public trackers as tiles, each one a "Track this too" away; their public
// check-ins as the feed draws them; their level and the badge they wear.
//
// Everything here is public, read from the AppView (dark until the consumer
// deploys: each part says it is coming online) or straight off their PDS.
// A blocked account shows only that it is blocked, with Unblock.
//
// Your own DID or handle goes to You (/profile), which another group builds;
// your own followers and following lists (/profile/<you>/followers) stay
// here, so You can link to them.
import { forwardRef, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, Navigate, useLocation, useParams } from 'react-router-dom'
import {
  Avatar,
  BackLink,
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
  RowIcon,
  Section,
  Segmented,
  Skeleton,
  SkeletonRow,
  SkeletonText,
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { FRIENDS_PATH, YOU_PATH, isMe, profilePath, useBack } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { usePeopleActor } from '../../hooks/usePeopleActor.js'
import { usePeopleStreak } from '../../hooks/usePeopleStreak.js'
import { useUserProfile } from '../../hooks/useUserProfile.js'
import { useUserLevel } from '../../hooks/useUserLevel.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { followUser, isFollowing, unblockUser, unfollowUser, useTrackers } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { supabase } from '../../services/supabase.js'
import { loadRelationship } from '../../services/feedService.js'
import { BADGES_BY_ID, levelingFromXp } from '../../utils/leveling.js'
import { levelWords } from '../../utils/levelText.js'
import { entriesFromItems } from '../../utils/feedItem.js'
import { cardGate, clusterItems } from '../../utils/friendsFeed.js'
import { PROFILE_TABS, countWords, isPeopleTab, levelChip, profileTab, streakWords, trackerTile } from '../../utils/friendsProfile.js'
import FriendCard from '../friends/FriendCard.jsx'
import { profileLink, shareLink } from '../friends/share.js'
import PublicTiles from './PublicTiles.jsx'
import { canReport, useModeration, whoWords } from './Moderation.jsx'
import s from './Profile.module.css'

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
  const { did, status } = usePeopleActor(actor)
  const hint = location.state?.hint || null
  // The URL's handle is the best name we have until their profile lands.
  const urlHandle = actor && !actor.startsWith('did:') ? actor.replace(/^@/, '') : ''
  const actorHint = useMemo(() => ({ handle: hint?.handle || urlHandle || undefined, displayName: hint?.displayName, avatar: hint?.avatar }), [hint?.handle, hint?.displayName, hint?.avatar, urlHandle])

  if (me && !isPeopleTab(tab)) return <Navigate to={YOU_PATH} replace />
  if (tab === null) return <NoSuchPage actor={actor} />
  if (status !== 'ready' || !did) return <Missing actor={actor} resolving={status === 'resolving'} />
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

function Missing({ actor, resolving }) {
  const titleId = useId()
  const back = useBack(FRIENDS_PATH, 'Friends')
  const { online } = useSync()
  const who = actor ? `@${String(actor).replace(/^@/, '')}` : 'This account'
  return (
    <Screen name="profile" labelledBy={titleId}>
      <ScreenHeader back={back} title={resolving ? who : 'Can’t find this account'} titleId={titleId} />
      <ScreenBody>
        {resolving ? (
          <Loading label="Finding the account">
            <SkeletonText lines={3} />
          </Loading>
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
   Pieces
   ========================================================================== */

/** Follow or Following, at once, through the offline-first store. */
export function FollowButton({ did, name, size = 'lg', full = false, variant }) {
  useTrackers() // re-render when follows change
  const following = isFollowing(did)
  const toggle = () => (following ? unfollowUser(did) : followUser(did))
  return (
    <Button
      variant={variant || (following ? 'secondary' : 'primary')}
      size={size}
      full={full}
      aria-label={name ? (following ? `Following ${name}. Unfollow` : `Follow ${name}`) : undefined}
      onClick={toggle}
    >
      {following ? 'Following' : 'Follow'}
    </Button>
  )
}

// A tab switch remounts the page when it moves between /profile/:actor and
// /profile/:actor/:tab (two routes), so the segment that had focus is gone.
// A press here hands focus to the new current segment once it mounts.
let armedAt = 0
const TabLink = forwardRef(function TabLink({ onClick, ...props }, ref) {
  return (
    <Link
      ref={ref}
      preventScrollReset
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

function Head({ did, actor, p, titleId, level, streak, mod, desktop }) {
  const { session } = useAuth()
  const back = useBack(FRIENDS_PATH, 'Friends')
  const name = p.effective.displayName || (p.handle ? `@${p.handle}` : 'An account')
  const handle = p.handle
  // whoWords says 'this account' when nothing names them.
  const person = { did, handle, name: p.effective.displayName || undefined }
  const followers = countWords(p.followerCount, p.countsKnown.followers, 'followers')
  const following = countWords(p.followingCount, p.countsKnown.following, 'following')
  const chip = levelChip(level)
  const streakText = streakWords(streak)
  const items = [
    ...(canReport ? [{ label: `Report ${whoWords(person)}`, icon: <Icons.flag size={18} />, onSelect: () => mod.report({ type: 'account', did, handle, name }) }] : []),
    p.blocked
      ? { label: `Unblock ${whoWords(person)}`, icon: <Icons.block size={18} />, onSelect: () => unblockUser(did) }
      : { label: `Block ${whoWords(person)}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person) },
    { label: 'Open on Bluesky', icon: <Icons.globe size={18} />, separated: true, onSelect: () => window.open(`https://bsky.app/profile/${encodeURIComponent(handle || did)}`, '_blank', 'noopener') },
  ]
  const share = () => shareLink({ url: profileLink({ did, handle, name }, session), title: name }, 'Profile link')
  return (
    <header className={s.head}>
      <div className={s.backRow}>
        <BackLink href={back.href} linkAs={Link} onClick={back.onClick}>
          {back.label}
        </BackLink>
        <span className={s.backTools}>
          {!desktop && <SyncStatus layout="phone" />}
          <Menu label={`More: report or block ${whoWords(person)}`} items={items} />
        </span>
      </div>
      <div className={s.who}>
        <Avatar name={p.effective.displayName || handle || ''} src={p.avatarUrl || undefined} size={76} />
        <h1 id={titleId} className={s.name}>
          {p.loading && !p.profile && !p.effective.displayName && !handle ? <Skeleton width={180} height={28} /> : name}
        </h1>
        {handle ? <p className={s.handle}>@{handle}</p> : <p className={s.handle}>{did}</p>}
        {p.effective.description && !p.blocked && <p className={s.bio}>{p.effective.description}</p>}
        {!p.blocked && (
          <div className={s.meta}>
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
            {p.supporter && (
              <Chip tone="neutral" size="sm" icon={<Icons.heart size={14} />} className={s.levelChip}>
                Supporter
              </Chip>
            )}
            <Link to={profilePath(actor, 'followers')} className={s.count}>
              {followers.figure && <strong>{followers.figure}</strong>} {followers.noun}
            </Link>
            <Link to={profilePath(actor, 'following')} className={s.count}>
              {following.figure && <strong>{following.figure}</strong>} {following.noun}
            </Link>
          </div>
        )}
        {!p.blocked && (
          <div className={s.actions}>
            <FollowButton did={did} name={name} full size="md" />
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

const dark = () => !supabase

function TrackersTab({ p, now, name }) {
  const { trackers } = useTrackers()
  const copies = useMemo(() => {
    const m = new Map()
    for (const t of trackers || []) if (t.value?.source?.uri && !m.has(t.value.source.uri)) m.set(t.value.source.uri, t)
    return m
  }, [trackers])
  const byTracker = useMemo(() => entriesFromItems(p.feed), [p.feed])
  const headId = useId()
  if (p.loading && !p.publicTrackers.length) {
    return (
      <Loading label="Loading their trackers" className={s.tileSkeletons}>
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} height={150} radius={24} />
        ))}
      </Loading>
    )
  }
  if (!p.publicTrackers.length) {
    return dark() ? (
      <Empty icon={<Icons.globe size={22} />} title="Their trackers are coming online">
        Public trackers show here once the social feed is switched on, each one ready to track too.
      </Empty>
    ) : (
      <Empty icon={<Icons.globe size={22} />} title="No public trackers yet">
        {`When ${name} makes a tracker public, it shows here.`}
      </Empty>
    )
  }
  const tiles = p.publicTrackers.map((row) => ({ row, tile: trackerTile(row, byTracker[row.uri] || [], now), copy: copies.get(row.uri) || null }))
  return (
    <section aria-labelledby={headId}>
      <h2 id={headId} className="sr">
        Public trackers
      </h2>
      <PublicTiles labelledBy={headId} tiles={tiles} />
    </section>
  )
}

function CheckinsTab({ did, p, now, desktop, mod }) {
  const { session } = useAuth()
  const viewer = session?.did || null
  const { follows } = useTrackers()
  const headId = useId()
  const [edge, setEdge] = useState(null)
  const [busy, setBusy] = useState(false)
  const [open, setOpen] = useState(() => new Set())
  const [counts, setCounts] = useState({})
  const needsEdge = p.feed.some((i) => i.engagement === 'following' || i.engagement === 'mutuals')
  useEffect(() => {
    if (!needsEdge || !viewer || viewer === did) return undefined
    let alive = true
    loadRelationship(viewer, did).then((r) => alive && setEdge(r?.ownerFollowsViewer ?? null))
    return () => {
      alive = false
    }
  }, [needsEdge, viewer, did])
  const cards = useMemo(
    () => clusterItems(p.feed).map((c) => ({ ...c, gate: cardGate(c, { viewerDid: viewer, follows: isFollowing, edge }) })),
    // follows re-runs the local half of the gate
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [p.feed, viewer, edge, follows],
  )
  const toggle = (id) =>
    setOpen((prev) => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  if (p.loading && !p.feed.length) {
    return (
      <Loading label="Loading their check-ins">
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  }
  if (!cards.length) {
    return dark() ? (
      <Empty icon={<Icons.people size={22} />} title="Their check-ins are coming online">
        Public check-ins show here once the social feed is switched on.
      </Empty>
    ) : (
      <Empty icon={<Icons.people size={22} />} title="No public check-ins yet">
        What they share in public shows here.
      </Empty>
    )
  }
  const older = async () => {
    setBusy(true)
    try {
      await p.loadOlder()
    } finally {
      setBusy(false)
    }
  }
  return (
    <section aria-labelledby={headId} className={s.feedTab}>
      <h2 id={headId} className="sr">
        Check-ins
      </h2>
      <ul role="list" className={s.feed}>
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
              mod={mod}
            />
          </li>
        ))}
      </ul>
      {p.feedMore && (
        <div className={s.more}>
          <Button variant="secondary" size="sm" busy={busy} busyLabel="Loading older check-ins" onClick={older}>
            Show older
          </Button>
        </div>
      )}
    </section>
  )
}

function BadgesTab({ level, name }) {
  if (dark() || !level) {
    return (
      <Empty icon={<Icons.star size={22} />} title={dark() ? 'Levels and badges are coming online' : 'No level yet'}>
        {dark() ? 'A level and the badge someone wears show here once the social feed is switched on.' : `${name} hasn’t earned a level from public activity yet.`}
      </Empty>
    )
  }
  const l = levelingFromXp(level.xp)
  const w = levelWords(l)
  const badge = level.equippedBadge ? BADGES_BY_ID[level.equippedBadge] : null
  return (
    <div className={s.badges}>
      <LevelCard level={l.level} title={l.title} xpToNext={w.left || undefined} nextLevel={w.left ? l.level + 1 : undefined} progress={w.pct / 100} note="From their public activity" />
      <Section title="The badge they wear" headingLevel={2}>
        {badge ? (
          <List label="Badge">
            <ListRow title={badge.name} subtitle={badge.desc} leading={<RowIcon tone="neutral" icon={<span className={s.badgeGlyph}>{badge.icon}</span>} />} />
          </List>
        ) : (
          <p className={s.quiet}>{`${name} hasn’t chosen a badge to wear.`}</p>
        )}
      </Section>
    </div>
  )
}

/* ==========================================================================
   The profile
   ========================================================================== */

function ProfileView({ did, actor, tab, hint }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  const now = useMinute()
  const p = useUserProfile(did, { actor: hint })
  const level = useUserLevel(did)
  const streak = usePeopleStreak(did, { active: !p.blocked })
  const mod = useModeration()
  const name = p.effective.displayName || (p.handle ? `@${p.handle}` : 'This account')
  const firstName = p.effective.displayName ? p.effective.displayName.split(' ')[0] : name

  let content
  if (p.blocked) {
    content = (
      <Empty
        icon={<Icons.block size={22} />}
        title={`You blocked ${whoWords({ handle: p.handle, name })}`}
        action={
          <Button variant="secondary" size="sm" onClick={() => unblockUser(did)}>
            Unblock
          </Button>
        }
      >
        You won’t see each other’s check-ins, likes or replies here.
      </Empty>
    )
  } else if (tab === 'check-ins') content = <CheckinsTab did={did} p={p} now={now} desktop={desktop} mod={mod} />
  else if (tab === 'badges') content = <BadgesTab level={level} name={firstName} />
  else content = <TrackersTab p={p} now={now} name={firstName} />

  return (
    <Screen name="profile" labelledBy={titleId}>
      <div className={s.page}>
        <Head did={did} actor={actor} p={p} titleId={titleId} level={level} streak={streak} mod={mod} desktop={desktop} />
        {!p.blocked && <ProfileTabs actor={actor} tab={tab} />}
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
  const { follows } = useTrackers()
  const mine = !!session?.did && did === session.did
  const p = useUserProfile(did, { actor: hint })
  const known = p.effective.displayName || (p.handle ? `@${p.handle}` : '')
  const name = mine ? 'You' : known || 'This account'
  const back = useBack(mine ? YOU_PATH : profilePath(actor), mine ? 'You' : known || 'Profile')
  // Your own following list is your follow records: it reads offline and at once.
  const dids = tab === 'following' && mine ? (follows || []).map((f) => f.value?.subject).filter(Boolean) : tab === 'following' ? p.followingDids : p.followerDids
  const rows = useProfiles(dids)
  const title = tab === 'following' ? 'Following' : 'Followers'
  const listKnown = tab === 'following' && mine ? true : !dark()

  let content
  if (!listKnown) {
    content = (
      <Empty icon={<Icons.people size={22} />} title={`${title} are coming online`}>
        {tab === 'followers' ? 'Who follows whom shows here once the social feed is switched on.' : 'Who they follow shows here once the social feed is switched on.'}
      </Empty>
    )
  } else if (p.loading && !dids.length) {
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
        {tab === 'followers' ? (mine ? 'When people follow you, they show here.' : `When people follow ${name}, they show here.`) : mine ? 'People you follow show here.' : `People ${name} follows show here.`}
      </Empty>
    )
  } else {
    content = (
      <List label={title}>
        {dids.map((d, i) => {
          const r = rows[i] || { did: d }
          const rowName = r.displayName || (r.handle ? `@${r.handle}` : 'An account')
          const me = d === session?.did
          // With no name to show, the DID tells one account from the next.
          const sub = r.displayName && r.handle ? `@${r.handle}` : !r.handle ? d : undefined
          return (
            <ListRow
              key={d}
              title={rowName}
              subtitle={sub}
              leading={<Avatar name={r.displayName || r.handle || ''} src={r.avatar || undefined} size={40} />}
              href={me ? YOU_PATH : profilePath(d)}
              linkAs={Link}
              chevron={false}
              trailing={me ? undefined : <FollowButton did={d} name={rowName} size="sm" variant="secondary" />}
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
