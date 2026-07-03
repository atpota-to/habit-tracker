import { useState, useEffect, useMemo } from 'react'
import { ExternalLink, Pencil } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadFollowCounts, loadSupporterSet } from '../services/feedService.js'
import { openUserProfile } from '../state/uiStore.js'
import { habitStreak, habitPeriod, habitTarget } from '../utils/metrics.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { pluralize } from '../utils/format.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { BADGES_BY_ID } from '../utils/leveling.js'
import { effectiveProfile } from '../utils/profile.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import FeedTimeline from './FeedTimeline.jsx'
import FadeImg from './FadeImg.jsx'
import LevelBadge from './LevelBadge.jsx'
import LevelProgressCard from './LevelProgressCard.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import EditProfileSheet from './EditProfileSheet.jsx'

function Stat({ val, label }) {
  return (
    <div className="stat">
      <div className="stat-val tnum">{val}</div>
      <div className="stat-label">{label}</div>
    </div>
  )
}

// Aggregate a few headline numbers from the user's trackers + entries.
function useProfileStats(trackers, entriesByTracker) {
  const active = trackers.filter((t) => !t.value?.archivedAt)
  const dates = new Set()
  let logged = 0
  for (const list of Object.values(entriesByTracker)) {
    for (const e of list || []) {
      if (e.value?.date) dates.add(e.value.date)
      logged++
    }
  }
  let doneMilestones = 0
  let bestStreak = 0
  for (const t of trackers) {
    // A streak lives on a Number tracker carrying a streak goal now.
    if (substrateOf(t) === 'number' && goalOf(t)?.type === 'streak') {
      bestStreak = Math.max(bestStreak, habitStreak(entriesByTracker[t.uri] || [], habitPeriod(t), habitTarget(t)))
    }
    // Only manual milestones persist `done`; linked ones derive it (no trackerUri).
    if (substrateOf(t) === 'project') doneMilestones += (t.value?.milestones || []).filter((m) => m.done && !m.trackerUri).length
  }
  return {
    trackers: active.length,
    logged: logged + doneMilestones,
    days: dates.size,
    bestStreak,
    public: active.filter((t) => t.value?.visibility === 'public').length,
  }
}

export default function ProfileView() {
  const { session } = useAuth()
  const { trackers, entriesByTracker, follows, profile } = useTrackers()
  const stats = useProfileStats(trackers, entriesByTracker)
  const { level, title, equippedBadge } = useLeveling()
  const flair = BADGES_BY_ID[equippedBadge]?.icon
  const eff = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])
  const handle = session?.handle
  const name = eff.displayName || 'You'
  const avatarUrl = useAvatarUrl(session?.did, eff.avatarBlob, eff.bskyAvatarUrl)
  const bannerUrl = useAvatarUrl(session?.did, eff.bannerBlob, null)
  const [editing, setEditing] = useState(false)

  // Following is authoritative from your own follow records (instant); followers
  // come from the AppView (0 until the consumer is live — degrades gracefully).
  const [followers, setFollowers] = useState(0)
  const [supporter, setSupporter] = useState(false)
  useEffect(() => {
    let alive = true
    if (session?.did) {
      loadFollowCounts(session.did).then((c) => alive && setFollowers(c.followers))
      loadSupporterSet([session.did]).then((s) => alive && setSupporter(s.has(session.did)))
    }
    return () => {
      alive = false
    }
  }, [session?.did, follows.length])

  // The follower/following counts open your public profile's People tab — the
  // same sheet others see when they tap you in the feed.
  const openPeople = () =>
    openUserProfile(session?.did, { handle, displayName: session?.displayName, avatar: session?.avatar }, 'people')

  return (
    <div className="stack gap-16">
      <div className="page-title" style={{ marginBottom: 0 }}>
        <h1>Profile</h1>
        <div className="row" style={{ gap: 6 }}>
          <button className="btn btn-icon btn-ghost" onClick={() => setEditing(true)} title="Edit profile" aria-label="Edit profile">
            <Pencil size={17} />
          </button>
        </div>
      </div>

      <div className="profile-card">
        {/* Banner box always reserves its 3:1 space — a solid placeholder when
            there's no banner (or while it loads), so the header never jumps. */}
        <div className="profile-banner">
          {bannerUrl && <FadeImg src={bannerUrl} alt="" />}
        </div>

        <div className="profile-head">
        {avatarUrl ? (
          <FadeImg className="profile-avatar" src={avatarUrl} alt="" />
        ) : (
          <div className="profile-avatar center" style={{ display: 'flex', fontWeight: 700, fontSize: '1.4rem' }}>
            {(name || '?')[0]?.toUpperCase()}
          </div>
        )}
        <div className="grow">
          <div className="profile-name row" style={{ gap: 6, flexWrap: 'wrap' }}>
            <span>{name}</span>
            <LevelBadge level={level} flair={flair} title={title} />
            <SupporterBadge show={supporter} />
          </div>
          {handle && <div className="small muted">@{handle}</div>}
          <div className="row" style={{ gap: 14, marginTop: 6 }}>
            <button className="linklike small" style={{ padding: 0 }} onClick={openPeople}>
              <span className="strong tnum">{follows.length}</span> <span className="muted">Following</span>
            </button>
            <button className="linklike small" style={{ padding: 0 }} onClick={openPeople}>
              <span className="strong tnum">{followers}</span> <span className="muted">Followers</span>
            </button>
          </div>
          {handle && (
            <a className="profile-link small" href={`https://bsky.app/profile/${handle}`} target="_blank" rel="noreferrer">
              View on Bluesky <ExternalLink size={12} />
            </a>
          )}
        </div>
        </div>

        {eff.description && <p className="profile-bio">{eff.description}</p>}
      </div>

      <LevelProgressCard />

      <div className="profile-stats">
        <Stat val={stats.trackers} label="trackers" />
        <Stat val={stats.logged} label="logged" />
        <Stat val={stats.days} label="days" />
        <Stat val={stats.bestStreak} label="best streak" />
      </div>

      <div>
        <div className="row spread" style={{ marginBottom: 10 }}>
          <h2 style={{ fontSize: '1.05rem' }}>Activity</h2>
          {stats.public > 0 && <span className="chip">{pluralize(stats.public, 'public tracker', 'public trackers')}</span>}
        </div>
        <FeedTimeline
          trackers={trackers}
          entriesByTracker={entriesByTracker}
          emptyHint="Log to a tracker and it shows up here as a timeline."
        />
      </div>

      <EditProfileSheet open={editing} onClose={() => setEditing(false)} />
    </div>
  )
}
