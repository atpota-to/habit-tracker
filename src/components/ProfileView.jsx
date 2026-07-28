import { useState, useEffect, useMemo } from 'react'
import { useNavigate } from 'react-router-dom'
import { ExternalLink, Pencil } from 'lucide-react'
import PageHead from './grain/PageHead.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Avatar from './grain/Avatar.jsx'
import Progress from './grain/Progress.jsx'
import CoreSample from './grain/CoreSample.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadFollowCounts, loadSupporterSet } from '../services/feedService.js'
import { openUserProfile, openAchievements, openEditProfile } from '../state/uiStore.js'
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
import SupporterBadge from './SupporterBadge.jsx'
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

// YOUR YEAR, as a CORE SAMPLE band — the same primitive the tracker list uses,
// so a year of showing up reads the way a month does, only compressed. The
// Observatory's 7×26 dot grid is retired: a band is one line of ink and it can
// carry a whole year without a second axis.
//
// 52 weekly cells, oldest → newest, today at the right edge. A week is `kept`
// when you were active on 4+ of its days, `partial` on 1–3, `missed` on none.
// An empty store yields an all-quiet band — no dates, no crash.
const YEAR_WEEKS = 52
function buildYearBand(entriesByTracker) {
  const activeDays = new Set()
  for (const list of Object.values(entriesByTracker)) {
    for (const e of list || []) if (e.value?.date) activeDays.add(e.value.date)
  }
  const totalDays = YEAR_WEEKS * 7
  const start = new Date()
  start.setHours(0, 0, 0, 0)
  start.setDate(start.getDate() - (totalDays - 1))
  const weeks = []
  let active = 0
  for (let w = 0; w < YEAR_WEEKS; w++) {
    let hit = 0
    let lastKey = null
    for (let d = 0; d < 7; d++) {
      const day = new Date(start)
      day.setDate(start.getDate() + w * 7 + d)
      lastKey = todayLocalDate(day)
      if (activeDays.has(lastKey)) {
        hit++
        active++
      }
    }
    // The final cell's date is today, so CoreSample marks it as today.
    weeks.push({ date: lastKey, state: hit >= 4 ? 'kept' : hit > 0 ? 'partial' : 'missed' })
  }
  return { weeks, active, totalDays }
}

// The Profile tab: who you are on this app, what you've built, and how far
// along you are. GRAIN — a flat identity block on paper, a bordered 4-up stat
// strip, the year as a core sample, then sections of unit rows. No orbit ring,
// no glass panels, no dot grid.
export default function ProfileView() {
  const { session } = useAuth()
  const navigate = useNavigate()
  const { trackers, entriesByTracker, follows, profile } = useTrackers()
  const stats = useProfileStats(trackers, entriesByTracker)
  const { level, title, progress, xp, earnedBadges, equippedBadge, referrals } = useLeveling()
  const flair = BADGES_BY_ID[equippedBadge]?.icon
  const nextScheme = nextSchemeUnlock(level)
  const eff = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])
  const handle = session?.handle
  const name = eff.displayName || 'You'
  const avatarUrl = useAvatarUrl(session?.did, eff.avatarBlob, eff.bskyAvatarUrl)
  const bannerUrl = useAvatarUrl(session?.did, eff.bannerBlob, null)

  const year = useMemo(() => buildYearBand(entriesByTracker), [entriesByTracker])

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

  const stat = (value, label, onClick, ariaLabel) => (
    <Btn onClick={onClick} ariaLabel={ariaLabel}>
      <span style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-start', gap: 'var(--sp-1)' }}>
        <span className="g-num">{value.toLocaleString()}</span>
        <span className="g-label">{label}</span>
      </span>
    </Btn>
  )

  return (
    <>
      <PageHead
        title="Profile"
        actions={
          <Btn size="sm" variant="quiet" icon={<Pencil size={14} />} onClick={openEditProfile}>
            Edit
          </Btn>
        }
      />

      {SHOW_PROFILE_BANNER && bannerUrl && <FadeImg className="g-banner-img" src={bannerUrl} alt="" />}

      {/* Identity, flat on paper: a square bordered avatar, the name, the handle. */}
      <div className="g-u4 g-u--top">
        <div className="g-row">
          <span className="g-inline g-grow" style={{ minWidth: 0 }}>
            <Avatar src={avatarUrl} name={name} size={48} />
            <span className="g-k g-k--stack g-grow g-trunc">
              <b className="g-trunc">
                {name} <SupporterBadge show={supporter} />
              </b>
              {handle && <span className="g-sub g-trunc">@{handle}</span>}
            </span>
          </span>
        </div>
      </div>

      {/* The level line — a derived value, so it reads in the accent. */}
      <Row
        onPress={openAchievements}
        label={flair ? `${flair} ${title}` : title}
        value={`Level ${level}`}
        tone="accent"
        chevron
      />

      {eff.description && <p className="g-lede g-mt-3">{eff.description}</p>}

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

      {/* 4-up stat strip — bordered cells, each tapping through to where it lives. */}
      <div
        className="g-cols-4 g-mt-4"
        role="group"
        aria-label="Profile stats"
        // 4-up where there is room, 2×2 on a phone — the caps labels must not
        // wrap inside a 75px cell.
        style={{ gridTemplateColumns: 'repeat(auto-fit, minmax(140px, 1fr))' }}
      >
        {stat(stats.trackers, 'Trackers', () => navigate('/'), 'Go to your trackers')}
        {stat(followers, 'Followers', openPeople, 'See your followers')}
        {stat(follows.length, 'Following', openPeople, 'See who you follow')}
        {stat(referrals, 'Referrals', () => navigate('/settings'), 'Invite friends')}
      </div>

      <Section label="Progression">
        <Group>
          <Progress label={`Toward Level ${level + 1}`} value={progress?.into ?? 0} max={progress?.span ?? 100} />
          <Row label="Total XP" value={`${xp.toLocaleString()} XP`} tone="accent" />
          <Row label={`Level ${level + 1} at`} value={`${(progress?.ceil ?? 0).toLocaleString()} XP`} tone="quiet" />
          {nextScheme && (
            <Row label="Next unlock" value={`${nextScheme.label} theme · Lv ${nextScheme.unlockLevel}`} tone="quiet" />
          )}
          {earnedBadges.length > 0 && (
            <Row
              onPress={openAchievements}
              label={pluralize(earnedBadges.length, 'badge', 'badges')}
              value={earnedBadges.slice(0, 6).map((b) => b.icon).join(' ')}
              chevron
            />
          )}
          <Row to="/leaderboard" label="Leaderboard" chevron />
        </Group>
      </Section>

      <Section label="Your year">
        <Group>
          <CoreSample
            label="Weeks active"
            days={year.weeks}
            cells={YEAR_WEEKS}
            value={`${year.active}/${year.totalDays}`}
            ariaLabel={`${year.active} active days in the last ${year.totalDays}`}
          />
          <Row label="Logged" value={stats.logged.toLocaleString()} />
          <Row label="Active days" value={stats.days.toLocaleString()} />
          <Row label="Best streak" value={pluralize(stats.bestStreak, 'day', 'days')} />
        </Group>
      </Section>

      <Section
        label="Activity"
        action={stats.public > 0 ? <span className="g-count">{stats.public} public</span> : null}
      >
        <FeedTimeline
          trackers={trackers}
          entriesByTracker={entriesByTracker}
          emptyHint="Log to a tracker and it shows up here as a timeline."
        />
      </Section>
    </>
  )
}
