import { useEffect, useMemo, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Avatar from './mt/Avatar.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import Line from './mt/log/Line.jsx'
import FollowButton from './FollowButton.jsx'
import FeedActivityCard from './FeedActivityCard.jsx'
import DiscoverTrackRow from './DiscoverTrackRow.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import LevelBadge from './LevelBadge.jsx'
import { useMinute } from './profile/useMinute.js'
import { useAuth } from '../hooks/useAuth.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import { useUserLevel } from '../hooks/useUserLevel.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { useTrackers, blockedDids } from '../state/trackerStore.js'
import { openUserProfile } from '../state/uiStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { effectiveProfile } from '../utils/profile.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'
import { formatCompact } from '../utils/format.js'
import {
  labelsByTracker,
  nowWord,
  publicTracks,
  recentFeedLines,
  weekWindow,
  weekWord,
  RECENT_COLS,
} from '../utils/profileView.js'
import {
  loadFollowCounts,
  loadFollowingDids,
  loadFollowerDids,
  loadUserFeed,
  loadPublicTrackers,
  loadSupporterSet,
} from '../services/feedService.js'
import { supabase } from '../services/supabase.js'

const FEED_PAGE = 30
const RECENT = 10

const SECTION_WORDS = [
  { id: 'activity', label: 'Activity' },
  { id: 'trackers', label: 'Trackers' },
  { id: 'people', label: 'People' },
]

// One person in the Followers / Following lists. The row holds two real
// controls — the identity opens their profile, the word follows them — so the
// row itself is a container, not a button (a button may not nest a button).
function PersonRow({ person }) {
  const open = () => openUserProfile(person.did, person)
  const name = person.displayName || person.handle || person.did.slice(0, 18)
  return (
    <Row style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}>
      <Avatar src={person.avatar} name={name} size={26} />
      <button type="button" className="mt-ident" onClick={open} aria-label={`View ${name}`}>
        <span className="mt-ellipsis">{name}</span>
        {person.handle ? <span className="mt-meta mt-dim mt-ellipsis">@{person.handle}</span> : null}
      </button>
      <FollowButton did={person.did} />
    </Row>
  )
}

// Resolve a list of DIDs into profile rows (batched via app.bsky getProfiles).
function useProfileRows(dids) {
  const [rows, setRows] = useState([])
  useEffect(() => {
    let alive = true
    if (!dids.length) {
      setRows([])
      return
    }
    getProfiles(dids).then((map) => {
      if (!alive) return
      setRows(dids.map((did) => map.get(did) || { did, handle: '', displayName: '', avatar: '' }))
    })
    return () => {
      alive = false
    }
  }, [dids])
  return rows
}

// `total` is the graph count from the AppView; `dids` is the page of it this
// list holds (loadFollowerDids caps at 200). The head speaks only when they
// differ ("200 of 340") — the counts line above already states the totals.
function PeopleList({ title, dids, total, emptyCopy }) {
  const rows = useProfileRows(dids)
  const capped = Number.isFinite(total) && total > dids.length
  return (
    <Section label={title} note={capped ? `${dids.length} of ${total.toLocaleString()}` : undefined}>
      {dids.length === 0 ? (
        <Empty copy={emptyCopy} />
      ) : (
        <Group as="ul">
          {rows.map((p) => (
            <li key={p.did}>
              <PersonRow person={p} />
            </li>
          ))}
        </Group>
      )}
    </Section>
  )
}

// Someone else's public profile — the body of the profile page (ProfilePage,
// /profile/:actor). `active` gates the data load; `actor` is what the opener
// already knew about the person ({ handle, displayName, avatar }), so the head
// paints before the profile round-trip.
//
// MULTITRACK §G "You" / Profile.dc.html: the identity block, one line of
// counts, their week as a mini multitrack, their latest marks as lines. The
// three lists (Activity · Trackers · People) hang off word choices below, so
// the `/profile/:did/:tab` deep links keep working.
//
// The ACTIONS are not here: Follow · Invite to a league · Report · Block are
// the artboard's foot, so the page declares `<ProfileActions/>` as the dock's
// action row (the desk foot's on a desktop).
//
// Everything shown is public data; it degrades to honest copy while the
// AppView consumer is dark.
export default function UserProfileBody({ did, actor, tab, active = true }) {
  const { session } = useAuth()
  const { follows, blocks, profile: myProfile } = useTrackers()
  const isMe = did && did === session?.did
  const blocked = !!did && !isMe && blocks.some((b) => b.value?.subject === did)
  const now = useMinute()

  const [customProfile, setCustomProfile] = useState(null)
  const [profile, setProfile] = useState(null)
  const [counts, setCounts] = useState({ followers: 0, following: 0 })
  const [supporter, setSupporter] = useState(false)
  const [section, setSection] = useState('activity')
  const [feed, setFeed] = useState([])
  const [feedMore, setFeedMore] = useState(false)
  const [publicTrackers, setPublicTrackers] = useState([])
  const [followerDids, setFollowerDids] = useState([])
  const [followingDids, setFollowingDids] = useState([])
  const [loading, setLoading] = useState(false)

  useEffect(() => {
    if (!active || !did) return
    let alive = true
    setProfile(actor || null)
    setSection(tab === 'people' || tab === 'trackers' ? tab : 'activity')
    setCounts({ followers: 0, following: 0 })
    setSupporter(false)
    setFeed([])
    setFeedMore(false)
    setPublicTrackers([])
    setFollowerDids([])
    setFollowingDids([])
    setLoading(true)
    Promise.all([
      getProfiles([did]),
      loadFollowCounts(did),
      loadSupporterSet([did]),
      loadUserFeed({
        did,
        viewerDid: session?.did,
        blockedDids: blockedDids(),
        limit: FEED_PAGE,
      }),
      loadPublicTrackers(did),
      loadFollowerDids(did),
      loadFollowingDids(did),
    ]).then(([profiles, c, supporters, items, pub, followers, following]) => {
      if (!alive) return
      setProfile(profiles.get(did) || actor || null)
      setCounts(c)
      setSupporter(supporters.has(did))
      setFeed(items)
      setFeedMore(items.length === FEED_PAGE)
      setPublicTrackers(pub)
      setFollowerDids(followers)
      setFollowingDids(following)
      setLoading(false)
    })
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, did])

  useEffect(() => {
    if (!active || !did) return
    if (isMe) {
      setCustomProfile(myProfile?.value || null)
      return
    }
    let alive = true
    setCustomProfile(null)
    getRecordFromPds(did, TRACKER_COLLECTIONS.profile, 'self')
      .then((r) => alive && setCustomProfile(r?.value || null))
      .catch(() => {})
    return () => {
      alive = false
    }
  }, [active, did, isMe, myProfile])

  const loadOlder = async () => {
    const cursor = feed[feed.length - 1]?.indexedAt
    if (!cursor) return
    const page = await loadUserFeed({
      did,
      viewerDid: session?.did,
      blockedDids: blockedDids(),
      limit: FEED_PAGE,
      before: cursor,
    })
    setFeed((prev) => {
      const seen = new Set(prev.map((i) => i.id))
      return [...prev, ...page.filter((i) => !seen.has(i.id))]
    })
    setFeedMore(page.length === FEED_PAGE)
  }

  const eff = effectiveProfile(customProfile, {
    handle: profile?.handle,
    displayName: profile?.displayName,
    avatar: profile?.avatar,
  })
  const name = eff.displayName || (did ? `${did.slice(0, 18)}…` : '')
  // Your own handle is in the session, so your public page still names you
  // while the AppView (and its profile read) is dark.
  const handle = profile?.handle || actor?.handle || (isMe ? session?.handle : '') || ''
  const avatarUrl = useAvatarUrl(did, eff.avatarBlob, eff.bskyAvatarUrl)
  const followingCount = isMe ? follows.length : Math.max(counts.following, followingDids.length)
  const followerCount = Math.max(counts.followers, followerDids.length)
  const dark = !supabase

  // Their level comes from the AppView (it is derived there for everyone);
  // YOUR OWN comes from the same local derivation the You tab reads, so your
  // public page still states it while the AppView is dark.
  const remote = useUserLevel(did)
  const mine = useLeveling()
  const theirLevel = isMe
    ? { level: mine.level, title: mine.title }
    : remote?.xp != null
      ? levelingFromXp(remote.xp)
      : null
  // The badge they equipped, as flair in front of the figure (§J allows this
  // one emoji beside a name: it is the reward they chose to wear).
  const theirFlair = BADGES_BY_ID[isMe ? mine.equippedBadge : remote?.equippedBadge]?.icon || ''

  const win = useMemo(() => weekWindow(now), [now])
  const board = useMemo(
    () => publicTracks(publicTrackers, feed, { window: win, now }),
    [publicTrackers, feed, win, now]
  )
  const labels = useMemo(() => labelsByTracker(publicTrackers), [publicTrackers])
  const recent = useMemo(() => recentFeedLines(feed, labels, { limit: RECENT }), [feed, labels])

  if (!did) return null

  // A figure nobody can read yet is withheld, not faked: an em dash, with the
  // reason in the label a screen reader gets (§I — never a false zero).
  const countWord = (n, known, label) => (
    <button
      type="button"
      className="mt-you-count"
      onClick={() => setSection('people')}
      aria-label={known ? `${n.toLocaleString()} ${label}, open the people list` : `${label}, no reading yet`}
      title={known ? undefined : 'No reading yet — this count comes online with the network view.'}
    >
      <span className="mt-num" aria-hidden="true">
        {known ? formatCompact(n) : '—'}
      </span>{' '}
      <span className="mt-dim" aria-hidden="true">
        {label}
      </span>
    </button>
  )

  const head = (
    <div className="mt-you-head">
      <Avatar src={avatarUrl} name={name} size={56} />
      <div className="mt-grow">
        <div className="mt-you-name mt-ellipsis">{name}</div>
        {handle ? <div className="mt-meta mt-dim mt-ellipsis">@{handle}</div> : null}
        {!blocked && eff.description ? <p className="mt-you-bio">{eff.description}</p> : null}
        <div className="mt-you-counts">
          {theirLevel ? (
            <span>
              <LevelBadge level={theirLevel.level} flair={theirFlair} />{' '}
              <span className="mt-dim">· {theirLevel.title}</span>
            </span>
          ) : null}
          {countWord(followerCount, !dark, 'followers')}
          {countWord(followingCount, !dark || isMe, 'following')}
          <SupporterBadge show={supporter} />
        </div>
        {handle ? (
          <p className="mt-mt-2">
            <Btn variant="text" href={`https://bsky.app/profile/${handle}`} target="_blank" rel="noreferrer">
              View @{handle} on Bluesky
            </Btn>
          </p>
        ) : null}
      </div>
    </div>
  )

  if (blocked) {
    return (
      <>
        {head}
        <Group>
          <Row
            k="Blocked"
            v="You blocked this account"
            note="They can’t see your activity on this app, and you won’t see theirs. Everything either of you logs stays a public record on the network. Unblock is in the foot."
          />
        </Group>
      </>
    )
  }

  return (
    <>
      {head}

      {/* While the AppView is dark there is nothing to draw and no way to get
          it, so the two blocks below fold away and the one honest sentence
          under the words carries the whole state — said once, not three times. */}
      {!dark ? (
        <>
          <Section
            label={`Their tracks · ${weekWord(now)}${board.tracks.length ? ` · ${board.tracks.length} public` : ''}`}
            action={<span className="mt-caps--s">{nowWord(now)}</span>}
          >
            {board.tracks.length === 0 ? (
              <p className="mt-copy mt-dim mt-mt-1">No public tracks yet.</p>
            ) : (
              <Timeline
                className="mt-you-tl"
                size="mini"
                zoom="week"
                window={win}
                now={now}
                tracks={board.tracks}
                marksByTrack={board.marksByTrack}
                rulerLabels={false}
                playheadLabel=""
              />
            )}
          </Section>

          <Section label="Recent">
            {recent.length === 0 ? (
              <p className="mt-copy mt-dim mt-mt-1">No public activity yet.</p>
            ) : (
              <div className="mt-log mt-you-recent" style={{ '--mt-logcols': RECENT_COLS }}>
                {recent.map((l) => (
                  <Line key={l.id} time={l.when} swatch={l.label} track={l.track} entry={l.entry} total={l.total} />
                ))}
              </div>
            )}
          </Section>
        </>
      ) : null}

      {!dark ? (
        <div className="mt-mt-3">
          <Words value={section} onChange={setSection} options={SECTION_WORDS} ariaLabel="Profile section" />
        </div>
      ) : null}

      {dark ? (
        <Empty
          title="Not switched on yet"
          copy="Other people’s activity, trackers and follows aren’t showing yet. They’ll appear here when it’s switched on."
        />
      ) : section === 'activity' ? (
        loading && feed.length === 0 ? (
          <SkeletonLines n={5} />
        ) : feed.length === 0 ? (
          <Empty title="No public activity yet" copy="Public logs from this account show up here." />
        ) : (
          <>
            {/* Every card here is this profile's owner — the head above already
                carries their name and the one Follow control. */}
            {feed.map((it) => (
              <FeedActivityCard key={it.id} item={it} hideFollow showActor={false} />
            ))}
            {feedMore ? (
              <div className="mt-mt-3">
                <Btn variant="line" block onClick={loadOlder}>
                  Show older activity
                </Btn>
              </div>
            ) : null}
          </>
        )
      ) : section === 'trackers' ? (
        loading && publicTrackers.length === 0 ? (
          <SkeletonLines n={3} />
        ) : publicTrackers.length === 0 ? (
          <Empty
            title="No public trackers yet"
            copy="Trackers set to public appear here, ready to save into your own account."
          />
        ) : (
          <Group>
            {publicTrackers.map((t) => (
              <DiscoverTrackRow key={t.uri} item={t} />
            ))}
          </Group>
        )
      ) : loading && followerDids.length === 0 && followingDids.length === 0 ? (
        <SkeletonLines n={6} />
      ) : (
        <>
          <PeopleList title="Followers" dids={followerDids} total={followerCount} emptyCopy="No followers yet." />
          <PeopleList
            title="Following"
            dids={followingDids}
            total={followingCount}
            emptyCopy="Not following anyone yet, or we haven’t seen it."
          />
        </>
      )}
    </>
  )
}

export { PersonRow, useProfileRows, PeopleList }
