import { useEffect, useMemo, useState } from 'react'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Avatar from './mt/Avatar.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import Line from './mt/log/Line.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import LevelBadge from './LevelBadge.jsx'
import { useMinute } from './profile/useMinute.js'
import { useChrome } from '../hooks/useChrome.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useAuth } from '../hooks/useAuth.js'
import { useLeveling } from '../hooks/useLeveling.js'
import { useAvatarUrl } from '../hooks/useAvatarUrl.js'
import { useTrackers, savePreferences } from '../state/trackerStore.js'
import { useNotifications, unreadCount } from '../state/notificationStore.js'
import {
  openAchievements,
  openEditProfile,
  openNotifications,
  openQuickLog,
  openUserProfile,
  openDetail,
} from '../state/uiStore.js'
import { loadFollowCounts, loadSupporterSet } from '../services/feedService.js'
import { supabase } from '../services/supabase.js'
import { effectiveProfile } from '../utils/profile.js'
import { setThemeChoice } from '../utils/theme.js'
import { formatCompact } from '../utils/format.js'
import { BADGES_BY_ID } from '../utils/leveling.js'
import { levelWords, nowWord, ownTracks, recentOwnLines, weekWindow, weekWord } from '../utils/profileView.js'

const PAPER_WORDS = [
  { id: 'light', label: 'Day' },
  { id: 'dark', label: 'Night' },
]

const RECENT = 10

// YOU — MULTITRACK §G, artboard Profile.dc.html.
//
// The bell, the theme toggle and the settings cog left the chrome, so this
// screen opens with the three rows that replace them. Then the person: a
// square avatar, the name at full voice, the handle, the bio and one line of
// counts. Then their week as a mini multitrack, the latest ten lines, and the
// progression rows. No tiles, no ring, no year grid.
export default function ProfileView() {
  const { session } = useAuth()
  const { trackers, entriesByTracker, follows, profile, preferences, runningTimer } = useTrackers()
  const { level, title, progress, earnedBadges, equippedBadge, referrals } = useLeveling()
  const { items, lastSeen } = useNotifications()
  const unread = unreadCount(items, lastSeen)
  const now = useMinute()

  // §C.2: on desktop the top bar's right slot is the screen's status line —
  // narrow caps, dim, figures with their scope.
  const isMobile = useIsMobile()
  const trackCount = trackers.filter((t) => !t.value?.archivedAt).length
  const chrome = useMemo(
    () => ({
      title: 'You',
      right: isMobile ? null : (
        <span className="mt-caps--l">
          {[`${trackCount} ${trackCount === 1 ? 'track' : 'tracks'}`, `level ${level}`, nowWord(now).toLowerCase()]
            .filter(Boolean)
            .join(' · ')}
        </span>
      ),
      // The Mark sheet is the app's one write-from-anywhere surface. Tracks
      // and the Log carry it in their transport; You is the tab that is
      // always there, so it carries it too — otherwise /quick-log is a live
      // URL nothing on this half of the app links to.
      act: (
        <>
          <Btn variant="line" onClick={openEditProfile}>
            Edit profile
          </Btn>
          <Btn variant="line" onClick={openQuickLog}>
            + Mark
          </Btn>
        </>
      ),
    }),
    [isMobile, trackCount, level, now]
  )
  useChrome(chrome)

  const eff = useMemo(() => effectiveProfile(profile?.value, session), [profile, session])
  const handle = session?.handle || ''
  const name = eff.displayName || handle || 'You'
  const avatarUrl = useAvatarUrl(session?.did, eff.avatarBlob, eff.bskyAvatarUrl)

  // The paper choice is the synced preference; a legacy 'system' value is not
  // a choice, so neither word is underlined until one is made.
  const prefs = preferences?.value
  const paper = prefs?.theme === 'light' || prefs?.theme === 'dark' ? prefs.theme : null
  const pickPaper = (v) => {
    setThemeChoice(v)
    savePreferences({ theme: v })
  }

  // Following is authoritative from your own follow records (instant);
  // followers come from the AppView. While it is dark that 0 is "no reading
  // yet", not "nobody" — the line withholds the figure rather than lying.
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

  const win = useMemo(() => weekWindow(now), [now])
  const board = useMemo(
    () => ownTracks(trackers, entriesByTracker, { window: win, now, runningTimer }),
    [trackers, entriesByTracker, win, now, runningTimer]
  )
  const recent = useMemo(
    () =>
      recentOwnLines(trackers, entriesByTracker, {
        now,
        limit: RECENT,
        runningTimer,
      }),
    [trackers, entriesByTracker, now, runningTimer]
  )
  const xp = levelWords({ level, title, progress })
  // The badge you chose to wear rides in front of the level (§J: content, not chrome).
  const equippedFlair = BADGES_BY_ID[equippedBadge]?.icon || ''

  // The follower / following words open your public profile's People list —
  // the same view others see when they tap you in a line.
  const openPeople = () =>
    openUserProfile(session?.did, { handle, displayName: session?.displayName, avatar: session?.avatar }, 'people')

  return (
    <>
      <Group>
        <Row
          k="Notifications"
          v={unread > 0 ? `${unread} new` : 'None new'}
          t="›"
          onClick={openNotifications}
          ariaLabel={unread > 0 ? `Notifications, ${unread} new` : 'Notifications'}
        />
        <Row k="Settings" v="Sharing, moderation, data" t="›" to="/settings" />
        <Row>
          <span className="mt-row-k">Paper</span>
          <Words value={paper} onChange={pickPaper} options={PAPER_WORDS} ariaLabel="Paper" />
          <span className="mt-row-t" aria-hidden="true" />
        </Row>
      </Group>

      <div className="mt-you-head">
        <Avatar src={avatarUrl} name={name} size={56} />
        <div className="mt-grow">
          <div className="mt-you-name mt-ellipsis">{name}</div>
          {handle ? <div className="mt-meta mt-dim mt-ellipsis">@{handle}</div> : null}
          {eff.description ? <p className="mt-you-bio">{eff.description}</p> : null}
          <div className="mt-you-counts">
            <span>
              <LevelBadge level={level} flair={equippedFlair} /> <span className="mt-dim">· {title}</span>
            </span>
            <button
              type="button"
              className="mt-you-count"
              onClick={openPeople}
              aria-label={
                appViewLive ? `${followers.toLocaleString()} followers, open the people list` : 'Followers, no reading yet'
              }
              title={appViewLive ? undefined : 'No reading yet — this count comes online with the network view.'}
            >
              <span className="mt-num" aria-hidden="true">
                {appViewLive ? formatCompact(followers) : '—'}
              </span>{' '}
              <span className="mt-dim" aria-hidden="true">
                followers
              </span>
            </button>
            <button
              type="button"
              className="mt-you-count"
              onClick={openPeople}
              aria-label={`${follows.length.toLocaleString()} following, open the people list`}
            >
              <span className="mt-num" aria-hidden="true">
                {formatCompact(follows.length)}
              </span>{' '}
              <span className="mt-dim" aria-hidden="true">
                following
              </span>
            </button>
            <SupporterBadge show={supporter} />
          </div>
        </div>
      </div>

      <Section label={`Your tracks · ${weekWord(now)}`} action={<span className="mt-caps--s">{nowWord(now)}</span>}>
        {board.tracks.length === 0 ? (
          <Empty
            title="No tracks yet"
            copy="Make one and its week shows up here, a lane at a time."
            action={
              <Btn variant="line" to="/">
                Go to Tracks
              </Btn>
            }
          />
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
            onOpenTrack={openDetail}
          />
        )}
      </Section>

      <Section label="Recent">
        {recent.length === 0 ? (
          <Empty title="Nothing logged yet" copy="Your latest marks land here, newest first." />
        ) : (
          <div className="mt-log mt-you-recent">
            {recent.map((l) => (
              <Line
                key={l.id}
                time={l.when}
                swatch={l.label}
                track={l.track}
                entry={l.entry}
                live={l.live}
                onPress={l.trackerUri ? () => openDetail(l.trackerUri) : undefined}
              />
            ))}
          </div>
        )}
      </Section>

      <Section label="Progress">
        <Group>
          <Row k="Level" v={xp.head} />
          {xp.span > 0 ? (
            <>
              <Row k="XP" v={xp.xp} />
              {/* The bar is the XP row's own underline: a filled ink line over
                  the grid ink a slot that has not happened yet is drawn in. */}
              <div
                className="mt-you-xp"
                role="progressbar"
                aria-valuemin={0}
                aria-valuemax={xp.span}
                aria-valuenow={xp.into}
                aria-valuetext={xp.xp}
              >
                <span className="mt-you-xp-fill" style={{ width: `${xp.pct}%` }} />
              </div>
            </>
          ) : null}
          <Row
            k="Achievements"
            v={earnedBadges.length > 0 ? `${earnedBadges.length} earned` : 'None yet'}
            t="›"
            onClick={openAchievements}
          />
          <Row k="Leaderboard" v="Ranked by XP" t="›" to="/leaderboard" />
          <Row
            k="Referrals"
            v={appViewLive ? `${formatCompact(referrals)} joined through you` : 'Coming online'}
            t="›"
            to="/settings"
          />
        </Group>
      </Section>
    </>
  )
}
