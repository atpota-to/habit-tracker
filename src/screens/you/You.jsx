// You (/profile; plan P5.5; artboard D16): your avatar, name and handle
// (your app profile wins field by field over Bluesky's, utils/profile.js),
// the badge you wear beside your name (in the name's own line of text, held
// to its last word, so a name that takes two lines still ends with it and
// the badge never has a line to itself), the supporter badge when you support
// the app (P6.15, D-47: a mark in the same run, after the badge worn, which a
// press explains; your status from the backend, or the public supporters
// table, so it shows as soon as either knows), and
// Edit; your followers and following under them (hooks/useYouFollows: each
// a link to its list on your profile, /profile/<your DID>/followers; the
// followers figure only once the AppView is known to answer, data-map §3.1);
// the level card (Level 9
// Committed, XP to the next level, the ink bar, your check-in streak) and
// your badges, both opening Achievements; then Settings as D16's rows
// (SettingsRows, the same rows the Settings page shows, less the Support
// row's "Supporter": the head says it) and Sign out (less "Signed in as":
// the head prints the handle).
//
// Phone: one column, as D16 (the level card and badges, then Settings).
// Desktop: the head across the top, Settings in the main column and the
// level and badges in a 340px rail beside it (spec 4.2: main flex 999 1
// 560px). When the window is too narrow for both (about 1000 to 1260px), the
// level card and badges sit side by side ABOVE Settings rather than wrapping
// under the whole list, below the fold: they come first, as on a phone
// (hooks/useYouRail measures the row). The DOM follows what you see on each,
// so Tab never jumps across.
import { Fragment, useId, useRef } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, LevelCard, ListRow, Loading, Section, Skeleton } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { SETTINGS_PATH, profilePath } from '../../app/nav.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useAvatarUrl } from '../../hooks/useAvatarUrl.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useLeveling } from '../../hooks/useLeveling.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useSupportInfo } from '../../hooks/useSupportInfo.js'
import { useIsSupporter } from '../../hooks/useSupporters.js'
import { useYouRail } from '../../hooks/useYouRail.js'
import { FromYouLink } from '../../hooks/useYouBack.js'
import { useYouFollows } from '../../hooks/useYouFollows.js'
import { useYouStreak } from '../../hooks/useYouStreak.js'
import { useTrackers } from '../../state/trackerStore.js'
import { effectiveProfile } from '../../utils/profile.js'
import { badgeGallery, badgesWord, levelCardProps, stackOrder, streakNote, youName } from '../../utils/youSettings.js'
import SettingsRows from '../settings/SettingsRows.jsx'
import { BadgeIcon, BadgeStack } from './BadgeIcon.jsx'
import LoadFailed from './LoadFailed.jsx'
import SupportCard from './SupportCard.jsx'
import SupporterBadge from './SupporterBadge.jsx'
import s from './You.module.css'

const NBSP = '\u00a0'

function Head({ titleId, wearing }) {
  const { session } = useAuth()
  const { profile } = useTrackers()
  const p = effectiveProfile(profile?.value, session)
  const avatarUrl = useAvatarUrl(session?.did, p.avatarBlob, p.bskyAvatarUrl)
  const { name, showHandle } = youName(profile?.value, session)
  const support = useSupportInfo()
  const listed = useIsSupporter(session?.did || null)
  const supporter = support.isSupporter || listed
  const { followers, following } = useYouFollows()
  // By DID: the lists open at once and offline (a handle would need looking
  // up first, and a failed lookup would call your own account missing).
  const actor = session?.did || session?.handle
  return (
    <header className={s.head}>
      <Avatar name={name} src={avatarUrl || undefined} size={60} className={s.avatar} />
      <div className={s.who}>
        <div className={s.nameRow}>
          <div className={s.nameLine}>
            <h1 id={titleId} className={s.name}>
              {name}
            </h1>
            {(wearing || supporter) && (
              // Text with the name: a no-break space, then each badge, kept
              // together, so the badges end the name's last line.
              <span className={s.wornHold}>
                {wearing && (
                  <>
                    {NBSP}
                    <span className={s.worn} role="img" aria-label={`Wearing ${wearing.name}`}>
                      <BadgeIcon id={wearing.id} size={24} />
                    </span>
                  </>
                )}
                {supporter && (
                  <>
                    {NBSP}
                    <SupporterBadge own className={s.supporter} />
                  </>
                )}
              </span>
            )}
          </div>
        </div>
        {showHandle && <span className={s.handle}>@{session.handle}</span>}
      </div>
      <Button variant="secondary" size="sm" pill href="/profile/edit" linkAs={Link} aria-label="Edit your profile" className={s.edit}>
        Edit
      </Button>
      {/* After Edit in the DOM: the grid draws it under the pair, so Tab follows the rows. */}
      <div className={s.meta}>
        {actor && (
          <span className={s.counts}>
            <Link to={profilePath(actor, 'followers')} className={s.count}>
              {followers.figure && <strong>{followers.figure}</strong>} {followers.noun}
            </Link>
            <Link to={profilePath(actor, 'following')} className={s.count}>
              {following.figure && <strong>{following.figure}</strong>} {following.noun}
            </Link>
          </span>
        )}
      </div>
    </header>
  )
}

// `children` end the stack in every branch: the Support card doesn't wait for the level.
function Progress({ leveling, earned, wear, wearing, children }) {
  const { status } = useTrackers()
  const streak = useYouStreak()
  // The same div in every branch: once a Try again lands, focus goes to
  // the level card that took the failed card's place.
  const wrap = useRef(null)
  const again = useLoadRetry('level', status === 'error', {
    target: () => wrap.current?.querySelector('a, button') || document.getElementById('main'),
  })
  // Before the first load lands (a new device, no snapshot) the store is
  // empty, so the level would read "Level 1" and "No badges yet": hold the
  // shapes instead; if that load failed, say so (they would never fill).
  if (status === 'error') {
    return (
      <div ref={wrap} className={s.progress}>
        <LoadFailed key={again.attempt} again={again} />
        {children}
      </div>
    )
  }
  if (status !== 'ready') {
    return (
      <div ref={wrap} className={s.progress}>
        <Loading label="Loading your level">
          <div className={s.levelSkeleton}>
            <Skeleton width="55%" height={26} />
            <Skeleton height={8} radius={4} />
            <Skeleton width="40%" height={13} />
          </div>
          <div className={s.badgesSkeleton}>
            <Skeleton circle size={34} />
            <Skeleton width="30%" height={16} />
          </div>
        </Loading>
        {children}
      </div>
    )
  }
  const card = levelCardProps(leveling)
  const note = streakNote(streak)
  return (
    <div ref={wrap} className={s.progress}>
      <LevelCard
        className={s.levelCard}
        level={card.level}
        title={card.title}
        xpToNext={card.xpToNext}
        nextLevel={card.nextLevel}
        progress={card.progress}
        label={card.label}
        note={note || undefined}
        href="/achievements"
        linkAs={FromYouLink}
      />
      <ListRow
        as="div"
        variant="filled"
        className={s.badgesRow}
        title={<span className={s.badgesTitle}>{badgesWord(earned.length)}</span>}
        leading={earned.length ? <BadgeStack ids={stackOrder(wear, wearing)} /> : <BadgeIcon id="firstSteps" locked />}
        href="/achievements"
        linkAs={FromYouLink}
      />
      {children}
    </div>
  )
}

export default function You() {
  const titleId = useId()
  const settingsId = useId()
  const phone = useIsMobile()
  const [layoutRef, railFits] = useYouRail(!phone)
  const leveling = useLeveling()
  const { earned, wear, wearing } = badgeGallery(leveling.earnedIds, leveling.equippedBadge)
  // Keyed, so a resize that moves the level and badges above or beside
  // Settings moves them rather than mounting them again.
  const progress = (
    <Fragment key="progress">
      <Progress leveling={leveling} earned={earned} wear={wear} wearing={wearing}>
        <SupportCard className={s.supportCard} />
      </Progress>
    </Fragment>
  )
  const settings = (
    <Section
      key="settings"
      id={settingsId}
      title="Settings"
      className={s.settings}
      action={{ label: 'All settings', href: SETTINGS_PATH, linkAs: Link }}
    >
      <SettingsRows layout="list" labelledBy={settingsId} supporterInHead handleInHead />
    </Section>
  )
  const rail = phone ? undefined : railFits ? 'beside' : 'above'
  return (
    <Screen name="you" labelledBy={titleId} className={s.screen}>
      <div className={s.column}>
        <Head titleId={titleId} wearing={wearing} />
        <div className={s.syncRow}>
          <SyncStatus layout="phone" />
        </div>
        <div ref={layoutRef} className={s.layout} data-rail={rail}>
          {phone || rail === 'above' ? [progress, settings] : [settings, progress]}
        </div>
      </div>
    </Screen>
  )
}
