import { useState, useEffect } from 'react'
import { ExternalLink } from 'lucide-react'
import Segmented from './Segmented.jsx'
import Row, { Group, List } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Avatar from './grain/Avatar.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'
import FollowButton from './FollowButton.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import FeedActivityCard from './FeedActivityCard.jsx'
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

// One person in the Followers/Following lists: a 2-unit row that opens their
// profile, with the follow toggle as a real nested control (hence `.g-row--pe`
// and a div-with-role rather than a button, which may not nest a button).
function PersonRow({ person }) {
  const open = () => openUserProfile(person.did, person)
  const name = person.displayName || person.handle || person.did.slice(0, 18)
  return (
    <Row
      units={2}
      press
      rowClassName="g-row--pe"
      role="button"
      tabIndex={0}
      onClick={open}
      onKeyDown={(e) =>
        e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), open())
      }
    >
      <span className="g-inline g-grow" style={{ minWidth: 0 }}>
        <Avatar src={person.avatar} name={name} size={28} />
        <span className="g-k g-k--stack g-grow g-trunc">
          <b>{name}</b>
          {person.handle && <span className="g-sub g-trunc">@{person.handle}</span>}
        </span>
      </span>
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
// list actually holds (loadFollowerDids caps at 200). The head speaks only when
// they differ ("200 of 340") — the Followers/Following rows above the tabs
// already state the totals, so an uncapped head count printed each number twice.
function PeopleList({ title, dids, total, emptyCopy }) {
  const rows = useProfileRows(dids)
  const capped = Number.isFinite(total) && total > dids.length
  return (
    <Section
      label={title}
      action={capped ? <span className="g-count">{`${dids.length} of ${total.toLocaleString()}`}</span> : undefined}
    >
      {dids.length === 0 ? (
        <p className="g-lede">{emptyCopy}</p>
      ) : (
        <List>
          {rows.map((p) => (
            <PersonRow key={p.did} person={p} />
          ))}
        </List>
      )}
    </Section>
  )
}

// The inner content of a user's public profile — shared by the bottom-sheet
// (UserProfileSheet) and the standalone page (ProfilePage). `active` gates the
// data load (the sheet passes `open`; the page passes `true`). Everything shown
// is public data; degrades gracefully while the AppView consumer is dark.
//
// GRAIN: a flat identity block on paper (square avatar, name, handle), a
// bordered 2-up count strip, then sections of rows. No banner card, no orbit,
// no glass.
export default function UserProfileBody({
  did,
  actor,
  tab,
  active = true,
  hideModeration = false,
  // The sheet puts the person's NAME in its title, so the identity block below
  // it carries the avatar and handle only rather than printing the name a
  // second time 60px lower. The standalone page (whose topbar title is generic)
  // leaves this off and keeps the full block.
  hideName = false,
}) {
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
    <>
      {SHOW_PROFILE_BANNER && bannerUrl && <FadeImg className="g-banner-img" src={bannerUrl} alt="" />}

      {/* Identity: square avatar, name (+ supporter mark), handle, and the
          actions cluster. In the sheet the ⋯ is lifted into the sheet header
          (hideModeration); the standalone page keeps both. The head's hairline
          above already opens the block — a `g-u--top` here doubled the rule. */}
      <div className="g-u4">
        <div className="g-row g-row--pe">
          <span className="g-inline g-grow" style={{ minWidth: 0 }}>
            <Avatar src={avatarUrl} name={name} size={48} />
            <span className="g-k g-k--stack g-grow g-trunc">
              {hideName && handle ? (
                <b className="g-trunc">
                  @{handle} <SupporterBadge show={supporter} />
                </b>
              ) : (
                <>
                  <b className="g-trunc">
                    {name} <SupporterBadge show={supporter} />
                  </b>
                  {handle && <span className="g-sub g-trunc">@{handle}</span>}
                </>
              )}
            </span>
          </span>
          {!isMe && (
            <span className="g-inline g-nowrap">
              {!blocked && <FollowButton did={did} />}
              {!hideModeration && <ModerationMenu target={{ type: 'account', did, handle }} />}
            </span>
          )}
        </div>
      </div>

      {/* The person's own words rank above the meta: bio directly under the
          name, then the link out, then the counts — the same order as the
          owner's Profile tab. */}
      {!blocked && eff.description && <p className="g-lede g-mt-4">{eff.description}</p>}

      {handle && (
        <Row
          href={`https://bsky.app/profile/${handle}`}
          target="_blank"
          rel="noreferrer"
          label="View on Bluesky"
          value={<ExternalLink size={13} />}
          tone="quiet"
        />
      )}

      {/* Two 2u rows, not two bordered tiles: the same pair of numbers, the same
          taps, on the unit grid and without the card-panels rule 2 bans. */}
      {!blocked && (
        <Group>
          <Row onPress={() => setSection('people')} label="Followers" value={followerCount.toLocaleString()} chevron />
          <Row onPress={() => setSection('people')} label="Following" value={followingCount.toLocaleString()} chevron />
        </Group>
      )}

      {blocked ? (
        <div className="g-mt-5">
          <EmptyState
            label="You’ve blocked this account"
            action={
              <Btn
                onClick={() => {
                  unblockUser(did)
                  pushToast('Unblocked', 'success')
                }}
              >
                Unblock
              </Btn>
            }
          >
            They can’t see your activity on this app, and you won’t see theirs. You can unblock anytime.
          </EmptyState>
        </div>
      ) : (
        <>
          <div className="g-mt-4">
            <Segmented
              value={section}
              onChange={setSection}
              ariaLabel="Profile section"
              block
              options={[
                { value: 'activity', label: 'Activity' },
                { value: 'trackers', label: 'Trackers' },
                { value: 'people', label: 'People' },
              ]}
            />
          </div>

          {dark ? (
            <div className="g-mt-4">
              <EmptyState label="Not switched on yet">
                Other people’s activity, trackers and follows aren’t showing yet. They’ll appear here when it’s
                switched on.
              </EmptyState>
            </div>
          ) : section === 'activity' ? (
            <Crossfade id={loading && feed.length === 0 ? 'load' : 'ready'} className="g-mt-4">
              {loading && feed.length === 0 ? (
                <FeedRowsSkeleton />
              ) : feed.length === 0 ? (
                <EmptyState label="No public activity yet">
                  Public logs from this account show up here.
                </EmptyState>
              ) : (
                <>
                  {/* Every card here is this profile's owner — the header above
                      already carries their name, avatar and the one Follow
                      control, so neither is redrawn 30 times down the list. */}
                  {feed.map((it) => (
                    <FeedActivityCard key={it.id} item={it} hideFollow showActor={false} />
                  ))}
                  {feedMore && (
                    <div className="g-mt-4">
                      <Btn block onClick={loadOlder}>
                        Show older activity
                      </Btn>
                    </div>
                  )}
                </>
              )}
            </Crossfade>
          ) : section === 'trackers' ? (
            <Crossfade id={loading && publicTrackers.length === 0 ? 'load' : 'ready'} className="g-mt-4">
              {loading && publicTrackers.length === 0 ? (
                <SkeletonRows rows={3} units={2} />
              ) : publicTrackers.length === 0 ? (
                <EmptyState label="No public trackers yet">
                  Trackers set to public appear here, ready to save into your own account.
                </EmptyState>
              ) : (
                <Group>
                  {publicTrackers.map((t) => (
                    <DiscoverTrackerCard key={t.uri} item={t} />
                  ))}
                </Group>
              )}
            </Crossfade>
          ) : (
            <Crossfade
              id={loading && followerDids.length === 0 && followingDids.length === 0 ? 'load' : 'ready'}
              className="g-mt-4"
            >
              {loading && followerDids.length === 0 && followingDids.length === 0 ? (
                <>
                  <PeopleRowsSkeleton rows={3} />
                  <PeopleRowsSkeleton rows={3} />
                </>
              ) : (
                <>
                  {/* Same order as the count rows above (Followers, then
                      Following), so the eye never crosses the two lists. */}
                  <PeopleList
                    title="Followers"
                    dids={followerDids}
                    total={followerCount}
                    emptyCopy="No followers yet."
                  />
                  <PeopleList
                    title="Following"
                    dids={followingDids}
                    total={followingCount}
                    emptyCopy="Not following anyone yet, or we haven’t seen it."
                  />
                </>
              )}
            </Crossfade>
          )}
        </>
      )}
    </>
  )
}

export { PersonRow, useProfileRows, PeopleList }
