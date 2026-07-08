import { useState, useEffect } from 'react'
import { ExternalLink, Radio, UserX } from 'lucide-react'
import Segmented from './Segmented.jsx'
import FollowButton from './FollowButton.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import FeedActivityCard, { Avatar } from './FeedActivityCard.jsx'
import DiscoverTrackerCard from './DiscoverTrackerCard.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import FadeImg from './FadeImg.jsx'
import Crossfade from './Crossfade.jsx'
import { FeedRowsSkeleton, PeopleRowsSkeleton } from './Skeletons.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, unblockUser, blockedDids } from '../state/trackerStore.js'
import { openUserProfile } from '../state/uiStore.js'
import { pushToast } from '../state/toastStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { effectiveProfile } from '../utils/profile.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import {
  loadFollowCounts,
  loadFollowingDids,
  loadFollowerDids,
  loadUserFeed,
  loadPublicTrackers,
  loadSupporterSet,
} from '../services/feedService.js'
import { supabase } from '../services/supabase.js'
import { SHOW_PROFILE_BANNER } from '../constants/features.js'

const FEED_PAGE = 30

// One person in the Followers/Following lists: profile row + follow toggle;
// tapping the row swaps to their profile.
function PersonRow({ person }) {
  const open = () => openUserProfile(person.did, person)
  return (
    <div
      className="people-row"
      onClick={open}
      onKeyDown={(e) => e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), open())}
      role="button"
      tabIndex={0}
    >
      <Avatar src={person.avatar} name={person.displayName || person.handle} size={32} />
      <div className="grow" style={{ minWidth: 0 }}>
        <div className="people-name truncate">{person.displayName || person.handle || person.did.slice(0, 18)}</div>
        {person.handle && <div className="people-handle truncate">@{person.handle}</div>}
      </div>
      <FollowButton did={person.did} />
    </div>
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

function PeopleList({ title, dids, emptyCopy }) {
  const rows = useProfileRows(dids)
  return (
    <div className="stack" style={{ gap: 8 }}>
      <div className="sec-label">
        {title} <span className="muted tnum">{dids.length}</span>
      </div>
      {dids.length === 0 ? (
        <p className="tiny muted" style={{ margin: 0 }}>
          {emptyCopy}
        </p>
      ) : (
        <div className="people-list">
          {rows.map((p) => (
            <PersonRow key={p.did} person={p} />
          ))}
        </div>
      )}
    </div>
  )
}

// The inner content of a user's public profile — shared by the bottom-sheet
// (UserProfileSheet) and the standalone page (ProfilePage). `active` gates the
// data load (the sheet passes `open`; the page passes `true`). Everything shown
// is public data; degrades gracefully while the AppView consumer is dark.
export default function UserProfileBody({ did, actor, tab, active = true, hideModeration = false }) {
  const { session } = useAuth()
  const { follows, blocks, profile: myProfile } = useTrackers()
  const isMe = did && did === session?.did
  const blocked = !!did && !isMe && blocks.some((b) => b.value?.subject === did)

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
      loadUserFeed({ did, viewerDid: session?.did, blockedDids: blockedDids(), limit: FEED_PAGE }),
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
    const page = await loadUserFeed({ did, viewerDid: session?.did, blockedDids: blockedDids(), limit: FEED_PAGE, before: cursor })
    setFeed((prev) => {
      const seen = new Set(prev.map((i) => i.id))
      return [...prev, ...page.filter((i) => !seen.has(i.id))]
    })
    setFeedMore(page.length === FEED_PAGE)
  }

  const eff = effectiveProfile(customProfile, { handle: profile?.handle, displayName: profile?.displayName, avatar: profile?.avatar })
  const name = eff.displayName || (did ? `${did.slice(0, 18)}…` : '')
  const handle = profile?.handle || ''
  const avatarUrl = useAvatarUrl(did, eff.avatarBlob, eff.bskyAvatarUrl)
  const bannerUrl = useAvatarUrl(did, eff.bannerBlob, null)
  const followingCount = isMe ? follows.length : Math.max(counts.following, followingDids.length)
  const followerCount = Math.max(counts.followers, followerDids.length)
  const dark = !supabase

  if (!did) return null
  return (
    <div className="stack gap-16">
      {/* Banner box reserves its 3:1 space — a solid placeholder when there's
          no banner (or while it loads). Hidden entirely while SHOW_PROFILE_BANNER
          is off (the head then sits straight on the sky). */}
      {SHOW_PROFILE_BANNER && (
        <div className="profile-banner">
          {bannerUrl && <FadeImg src={bannerUrl} alt="" />}
        </div>
      )}
      {/* Identity row: avatar · name/handle/link · a right-aligned actions cluster
          (Follow + ⋯). In the sheet the ⋯ is lifted into the sheet header
          (hideModeration), leaving just Follow here; the standalone page keeps both.
          Counts moved to their own full-width tile row below so the display name
          gets the whole line and no longer truncates to a few characters. */}
      <div className="profile-head">
        <Avatar src={avatarUrl} name={name} size={64} />
        <div className="profile-ident">
          <div className="profile-name">
            <span className="truncate">{name}</span>
            <SupporterBadge show={supporter} />
          </div>
          {handle && <div className="profile-handle truncate">@{handle}</div>}
          {handle && (
            <a className="profile-link small" href={`https://bsky.app/profile/${handle}`} target="_blank" rel="noreferrer">
              View on Bluesky <ExternalLink size={12} />
            </a>
          )}
        </div>
        {!isMe && (
          <div className="profile-actions">
            {!blocked && <FollowButton did={did} />}
            {!hideModeration && <ModerationMenu target={{ type: 'account', did, handle }} />}
          </div>
        )}
      </div>

      {!blocked && (
        <div className="profile-counts">
          <button className="profile-count" onClick={() => setSection('people')}>
            <span className="profile-count-val tnum">{followingCount}</span>
            <span className="profile-count-label">Following</span>
          </button>
          <button className="profile-count" onClick={() => setSection('people')}>
            <span className="profile-count-val tnum">{followerCount}</span>
            <span className="profile-count-label">Followers</span>
          </button>
        </div>
      )}

      {blocked ? (
        <div className="empty">
          <div className="empty-icon">
            <UserX size={24} />
          </div>
          <h3>You’ve blocked this account</h3>
          <p className="muted" style={{ marginTop: 6 }}>
            They can’t see your activity on this app, and you won’t see theirs. You can unblock anytime.
          </p>
          <button
            className="btn"
            style={{ marginTop: 12 }}
            onClick={() => {
              unblockUser(did)
              pushToast('Unblocked', 'success')
            }}
          >
            Unblock
          </button>
        </div>
      ) : (
        <>
          {eff.description && <p className="profile-bio">{eff.description}</p>}

          <Segmented
            value={section}
            onChange={setSection}
            options={[
              { value: 'activity', label: 'Activity' },
              { value: 'trackers', label: 'Trackers' },
              { value: 'people', label: 'People' },
            ]}
          />

          {dark ? (
            <div className="empty">
              <div className="empty-icon">
                <Radio size={24} />
              </div>
              <h3>Profiles are coming online</h3>
              <p className="muted" style={{ marginTop: 6 }}>
                Public activity, trackers, and the follow graph appear here once the shared AppView is live.
              </p>
            </div>
          ) : section === 'activity' ? (
            <Crossfade id={loading && feed.length === 0 ? 'load' : 'ready'}>
              {loading && feed.length === 0 ? (
                <FeedRowsSkeleton />
              ) : feed.length === 0 ? (
                <p className="tiny muted" style={{ margin: 0 }}>
                  No public activity yet.
                </p>
              ) : (
                <div className="feed-list">
                  {/* Every card here is this profile's owner — the header already
                      carries the one Follow control, so suppress the per-card one. */}
                  {feed.map((it) => (
                    <FeedActivityCard key={it.id} item={it} hideFollow />
                  ))}
                  {feedMore && (
                    <button className="btn btn-block" onClick={loadOlder}>
                      Show older activity
                    </button>
                  )}
                </div>
              )}
            </Crossfade>
          ) : section === 'trackers' ? (
            <Crossfade id={loading && publicTrackers.length === 0 ? 'load' : 'ready'}>
              {loading && publicTrackers.length === 0 ? (
                <div className="stack sk-soft" style={{ gap: 10 }} aria-hidden="true">
                  {[0, 1].map((i) => (
                    <div className="sk-card" key={i}>
                      <div className="sk-row">
                        <div className="skel sk-circle" />
                        <div className="grow stack" style={{ gap: 6 }}>
                          <div className="skel" style={{ height: 13, width: '60%' }} />
                          <div className="skel" style={{ height: 10, width: '35%' }} />
                        </div>
                      </div>
                      <div className="skel" style={{ height: 40, width: '100%' }} />
                    </div>
                  ))}
                </div>
              ) : publicTrackers.length === 0 ? (
                <p className="tiny muted" style={{ margin: 0 }}>
                  No public trackers yet.
                </p>
              ) : (
                <div className="stack" style={{ gap: 10 }}>
                  {publicTrackers.map((t) => (
                    <DiscoverTrackerCard key={t.uri} item={t} />
                  ))}
                </div>
              )}
            </Crossfade>
          ) : (
            <Crossfade id={loading && followerDids.length === 0 && followingDids.length === 0 ? 'load' : 'ready'}>
              {loading && followerDids.length === 0 && followingDids.length === 0 ? (
                <div className="stack gap-16">
                  <PeopleRowsSkeleton rows={3} />
                  <PeopleRowsSkeleton rows={3} />
                </div>
              ) : (
                <div className="stack gap-16">
                  <PeopleList
                    title="Following"
                    dids={followingDids}
                    emptyCopy="Not following anyone yet (or the AppView hasn’t indexed it)."
                  />
                  <PeopleList
                    title="Followers"
                    dids={followerDids}
                    emptyCopy="No followers indexed yet."
                  />
                </div>
              )}
            </Crossfade>
          )}
        </>
      )}
    </div>
  )
}

export { PersonRow, useProfileRows, PeopleList }
