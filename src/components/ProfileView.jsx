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
import { supabase } from '../services/supabase.js'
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
  // While the AppView is unreachable those 0s are "no reading yet", not
  // "nobody" — the rows withhold the number rather than print a false zero.
  const appViewLive = !!supabase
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
    <>
      {/* THE TITLE IS THE SUBJECT — the same move UserProfileSheet made: the
          page's full voice goes to the person, the handle is the head's one dim
          line, and "Profile" only fills in when there is no name to speak. */}
      <PageHead
        title={eff.displayName || 'Profile'}
        note={handle ? `@${handle}` : undefined}
        actions={
          <Btn size="sm" variant="quiet" icon={<Pencil size={14} />} onClick={openEditProfile}>
            Edit
          </Btn>
        }
      />

      {SHOW_PROFILE_BANNER && bannerUrl && <FadeImg className="g-banner-img" src={bannerUrl} alt="" />}

      {/* Identity, flat on paper: the square bordered avatar (name + handle
          live in the head now). The head's own hairline opens this block — a
          `g-u--top` here doubled the rule to the page's only 2px line. */}
      <div className="g-u4">
        <div className="g-row">
          <span className="g-inline g-grow" style={{ minWidth: 0 }}>
            <Avatar src={avatarUrl} name={name} size={48} />
            <SupporterBadge show={supporter} />
          </span>
        </div>
      </div>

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

      {/* THE COUNTS ARE ROWS, NOT TILES. This was a `g-cols-4` grid of bordered
          <button> panels — 172×44 cells in a 2×2 at 390px, collapsing to four
          full-width 288×44 boxes at 320px: 230px of page for four numbers, in
          card-panels Grain rule 2 bans and at a 44px height that is on no unit.
          Four 2u rows say the same thing in 224px, on the grid, with the same
          tap targets and no panel. */}
      <Section label="Counts">
        <Group>
          <Row
            onPress={() => navigate('/')}
            label="Trackers"
            sub={stats.public > 0 ? `${stats.public} public` : 'None public yet'}
            value={stats.trackers.toLocaleString()}
            chevron
          />
          {/* Followers/referrals are AppView reads — no number until there is
              a reading. Following is your own records, so its 0 is real. */}
          <Row
            onPress={openPeople}
            label="Followers"
            sub={appViewLive ? undefined : 'Coming online'}
            value={appViewLive ? followers.toLocaleString() : undefined}
            chevron
          />
          <Row onPress={openPeople} label="Following" value={follows.length.toLocaleString()} chevron />
          <Row
            onPress={() => navigate('/settings')}
            label="Referrals"
            sub={appViewLive ? undefined : 'Coming online'}
            value={appViewLive ? referrals.toLocaleString() : undefined}
            chevron
          />
        </Group>
      </Section>

      <Section label="Progression">
        <Group>
          {/* The level line leads the cluster it summarises — a derived value,
              so it reads in the accent, directly above the bar that feeds it. */}
          <Row
            onPress={openAchievements}
            label={flair ? `${flair} ${title}` : title}
            value={`Level ${level}`}
            tone="accent"
            chevron
          />
          {/* One gap, one row. This used to be three: "Toward Level 8 … 3%",
              "Total XP 2,120 XP" and "Level 8 at 2,800 XP" — the next level
              named twice under different labels, two rows apart, to express a
              single 680 XP gap.
              Both halves must measure the SAME thing: the fraction printed in
              the label is the fraction the bar draws. Printing cumulative XP
              (2,120 / 2,800) beside a within-level bar (20 / 700) made the row
              read 76% and draw 3%. */}
          <Progress
            label={`Toward level ${level + 1} · ${(progress?.into ?? 0).toLocaleString()} / ${(progress?.span ?? 0).toLocaleString()} XP`}
            value={progress?.into ?? 0}
            max={progress?.span ?? 100}
          />
          {nextScheme && (
            <Row label="Next unlock" value={`${nextScheme.label} theme · Lv ${nextScheme.unlockLevel}`} tone="quiet" />
          )}
          {earnedBadges.length > 0 && (
            <Row
              onPress={openAchievements}
              label={pluralize(earnedBadges.length, 'badge', 'badges')}
              // All of them, so the count and the glyphs agree: slicing to 6
              // under a "7 badges" label left a reader hunting for the missing
              // one. Past 8 an explicit "+N" says so rather than silently cutting.
              value={
                earnedBadges.length > 8
                  ? `${earnedBadges.slice(0, 8).map((b) => b.icon).join(' ')} +${earnedBadges.length - 8}`
                  : earnedBadges.map((b) => b.icon).join(' ')
              }
              chevron
            />
          )}
          <Row to="/leaderboard" label="Leaderboard" chevron />
        </Group>
      </Section>

      <Section label="Your year">
        <Group>
          {/* "Weeks active" needed 87px of an 85px label cell, so it rendered as
              "W…" — and its "30/364" reading was days, not weeks, repeating the
              "Active days" row below it. 52 cells eat 259px of a 390px row, so
              the label has to be short: it names what ONE CELL is, and the
              count it was mislabelling lives on its own row underneath. */}
          <CoreSample
            label="By week"
            days={year.weeks}
            cells={YEAR_WEEKS}
            ariaLabel={`${year.active} active days in the last ${year.totalDays}`}
          />
          <Row label="Active days" value={`${year.active} of ${year.totalDays}`} />
          <Row label="Logged" value={stats.logged.toLocaleString()} />
          <Row label="Best streak" value={pluralize(stats.bestStreak, 'day', 'days')} />
        </Group>
      </Section>

      {/* No outer "Activity" head: FeedTimeline's own day heads ("Today ·
          2 entries") already carry the caps voice and the counts — a section
          label above them was a second caps head over the same block. */}
      <FeedTimeline
        trackers={trackers}
        entriesByTracker={entriesByTracker}
        pageSize={30}
        emptyHint="Log to a tracker and it shows up here as a timeline."
      />
    </>
  )
}
