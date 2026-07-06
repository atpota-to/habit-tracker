import { useState, useEffect, useMemo } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Award, ChevronRight, ExternalLink, Pencil, Trophy } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadFollowCounts, loadSupporterSet } from '../services/feedService.js'
import { openUserProfile, openAchievements } from '../state/uiStore.js'
import { habitStreak, habitPeriod, habitTarget } from '../utils/metrics.js'
import { substrateOf, goalOf } from '../constants/kinds.js'
import { pluralize } from '../utils/format.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { BADGES_BY_ID, nextSchemeUnlock } from '../utils/leveling.js'
import { effectiveProfile } from '../utils/profile.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import { todayLocalDate } from '../services/trackerService.js'
import FeedTimeline from './FeedTimeline.jsx'
import FadeImg from './FadeImg.jsx'
import OrbitAvatar from './OrbitAvatar.jsx'
import EditProfileSheet from './EditProfileSheet.jsx'
import { SHOW_PROFILE_BANNER } from '../constants/features.js'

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

// YOUR YEAR: the last ~26 weeks as weekday-aligned cells. Leading nulls pad the
// first column so rows read as days-of-week; every cell after that is
// { key, active } with `active` = any entry dated that local day. Empty stores
// yield an all-quiet grid — no dates, no crash.
const YEAR_WEEKS = 26
function buildYearCells(entriesByTracker) {
  const activeDays = new Set()
  for (const list of Object.values(entriesByTracker)) {
    for (const e of list || []) if (e.value?.date) activeDays.add(e.value.date)
  }
  const total = YEAR_WEEKS * 7
  const start = new Date()
  start.setHours(0, 0, 0, 0)
  start.setDate(start.getDate() - (total - 1))
  // Monday-start weekday padding, matching every other calendar in the app
  // (metrics.startOfWeek / analytics.calendarCells are all Monday-first).
  const cells = Array.from({ length: (start.getDay() + 6) % 7 }, () => null)
  for (let i = 0; i < total; i++) {
    const d = new Date(start)
    d.setDate(start.getDate() + i)
    const key = todayLocalDate(d)
    cells.push({ key, active: activeDays.has(key) })
  }
  return cells
}

export default function ProfileView() {
  const { session } = useAuth()
  const navigate = useNavigate()
  const { trackers, entriesByTracker, follows, profile } = useTrackers()
  const stats = useProfileStats(trackers, entriesByTracker)
  const { level, title, progress, xp, earnedBadges, equippedBadge, referrals } = useLeveling()
  const flair = BADGES_BY_ID[equippedBadge]?.icon
  const pct = Math.round((Number.isFinite(progress?.pct) ? progress.pct : 0) * 100)
  const nextScheme = nextSchemeUnlock(level)
  const eff = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])
  const handle = session?.handle
  const name = eff.displayName || 'You'
  const avatarUrl = useAvatarUrl(session?.did, eff.avatarBlob, eff.bskyAvatarUrl)
  const bannerUrl = useAvatarUrl(session?.did, eff.bannerBlob, null)
  const [editing, setEditing] = useState(false)

  const yearCells = useMemo(() => buildYearCells(entriesByTracker), [entriesByTracker])
  const yearActive = yearCells.reduce((n, c) => n + (c?.active ? 1 : 0), 0)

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
      {/* ---- glance zone: identity DIRECTLY on the sky (no glass). A custom
          banner shows only as a soft masked band behind it — the sky must still
          read through. ---- */}
      <header className="pf-identity">
        {SHOW_PROFILE_BANNER && bannerUrl && (
          <div className="pf-identity-banner" aria-hidden="true">
            <FadeImg src={bannerUrl} alt="" />
          </div>
        )}
        <OrbitAvatar avatarUrl={avatarUrl} fallbackInitial={(name || '?')[0]?.toUpperCase()} percent={pct} size={72} />
        <h1 className="pf-name">{name}</h1>
        {(handle || supporter) && (
          <div className="pf-handle">
            {handle && <span>@{handle}</span>}
            {handle && supporter && <span aria-hidden="true"> · </span>}
            {supporter && <span className="pf-supporter">♥ Supporter</span>}
          </div>
        )}
        <button type="button" className="pf-level-chip" onClick={openAchievements} title="Achievements & rewards">
          {flair && <span className="pf-level-flair" aria-hidden="true">{flair}</span>}
          {title} · Level {level}
        </button>
        {eff.description && <p className="pf-bio">{eff.description}</p>}
        <div className="pf-ident-actions">
          <button type="button" className="btn btn-ghost pf-ghost" onClick={() => setEditing(true)}>
            <Pencil size={14} /> Edit profile
          </button>
          {handle && (
            <a className="btn btn-ghost pf-ghost" href={`https://bsky.app/profile/${handle}`} target="_blank" rel="noreferrer">
              View on Bluesky <ExternalLink size={12} />
            </a>
          )}
        </div>
      </header>

      {/* ---- XP: the level instrument on glass ---- */}
      <section className="pf-panel pf-xp" aria-label="Level progress">
        <div className="row spread">
          <span className="pf-reading">
            XP <span className="tnum">{xp.toLocaleString()}</span>
          </span>
          <div className="row" style={{ gap: 2 }}>
            <Link to="/leaderboard" className="btn btn-icon btn-ghost" title="Leaderboard" aria-label="Leaderboard">
              <Trophy size={16} />
            </Link>
            <button type="button" onClick={openAchievements} className="btn btn-icon btn-ghost" title="Achievements & rewards" aria-label="Achievements">
              <Award size={16} />
            </button>
          </div>
        </div>
        <div className="level-bar" role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100} aria-label={`XP toward Level ${level + 1}`}>
          <div className="level-bar-fill" style={{ width: `${pct}%` }} />
        </div>
        <div className="row spread">
          <span className="pf-mono">LV {level}</span>
          <span className="pf-mono">
            LV {level + 1} AT {(progress?.ceil ?? 0).toLocaleString()}
          </span>
        </div>
        {nextScheme && (
          <div className="pf-next">
            <span className="pf-mono">NEXT UNLOCK</span>
            <span className="scheme-dot" style={{ background: nextScheme.swatch }} />
            <span className="pf-next-name">{nextScheme.label} theme</span>
            <span className="pf-mono" style={{ marginLeft: 'auto' }}>
              LV {nextScheme.unlockLevel}
            </span>
          </div>
        )}
      </section>

      {/* ---- 4-up stat strip — each count taps through to where it lives ---- */}
      <div className="pf-stats" role="group" aria-label="Profile stats">
        <button type="button" className="pf-stat" onClick={() => navigate('/')} title="Go to your trackers">
          <span className="pf-stat-val tnum">{stats.trackers}</span>
          <span className="pf-stat-label">Trackers</span>
        </button>
        <button type="button" className="pf-stat" onClick={openPeople} title="See your followers">
          <span className="pf-stat-val tnum">{followers}</span>
          <span className="pf-stat-label">Followers</span>
        </button>
        <button type="button" className="pf-stat" onClick={openPeople} title="See who you follow">
          <span className="pf-stat-val tnum">{follows.length}</span>
          <span className="pf-stat-label">Following</span>
        </button>
        <button type="button" className="pf-stat" onClick={() => navigate('/settings')} title="Invite friends (Settings)">
          <span className="pf-stat-val tnum">{referrals}</span>
          <span className="pf-stat-label">Referrals</span>
        </button>
      </div>

      {/* ---- badges (equip flow lives in the Achievements sheet) ---- */}
      {earnedBadges.length > 0 && (
        <section className="pf-panel" aria-label="Badges">
          <button type="button" onClick={openAchievements} className="level-badges-row" title="View achievements">
            <div className="badge-chips">
              {earnedBadges.slice(0, 6).map((b) => (
                <span key={b.id} className="badge-chip" title={`${b.name} — ${b.desc}`}>
                  {b.icon}
                </span>
              ))}
            </div>
            <span className="tiny muted row" style={{ gap: 2 }}>
              {pluralize(earnedBadges.length, 'badge', 'badges')} <ChevronRight size={13} />
            </span>
          </button>
        </section>
      )}

      {/* ---- YOUR YEAR: ~26 weeks of active days as glowing dots. The mono
          meta rows carry the readings for screen readers; the grid is décor. ---- */}
      <section className="pf-panel pf-year" aria-label="Your year">
        <div className="row spread">
          <span className="pf-label">Your year</span>
          <span className="pf-mono">
            {yearActive}/{YEAR_WEEKS * 7} DAYS
          </span>
        </div>
        <div className="pf-year-grid" aria-hidden="true">
          {yearCells.map((c, i) =>
            c ? <i key={c.key} className={c.active ? 'on' : ''} /> : <i key={`pad-${i}`} className="pad" />,
          )}
        </div>
        <div className="row spread">
          <span className="pf-mono">LOGGED {stats.logged.toLocaleString()}</span>
          <span className="pf-mono">DAYS {stats.days.toLocaleString()}</span>
          <span className="pf-mono">BEST STREAK {stats.bestStreak}</span>
        </div>
      </section>

      <div>
        <div className="row spread" style={{ marginBottom: 10 }}>
          <h2 className="sec-label">Activity</h2>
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
