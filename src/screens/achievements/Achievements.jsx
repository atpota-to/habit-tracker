// Achievements (/achievements; plan P6.13; not drawn, built from the
// primitives): your level and title with the XP to the next level (the
// LevelCard, D16's) and the way to the leaderboard; the badge you wear
// beside your name on You (one of the ones you have earned, or none), the
// badges still to earn and how, and how your XP was earned. The level-up
// toast's "See it" opens this page.
//
// Badges come in families (a streak of 7, 30, 100 and 365 days; D-44): the
// choice offers the furthest of each, and Still to earn only the next one, the
// nearest first with how far along it is ("24 of 30"), the first with a bar.
//
// XP is derived, never stored (utils/leveling.js): from this device's records,
// or the AppView's figure where that is the higher (it also counts invites,
// which only other people's records hold). What a private space earned counts
// here and not in the level other people see, which the page says when there is
// any. Badges always come from this device.
// The badge you wear is the one thing written: the progress record's
// `equippedBadge`, through the offline-first outbox (equipBadge), and a public
// one, so its section says so (the page's one privacy sentence). A badge
// you wore and then lost (its trackers deleted, the people unfollowed) is still
// named by the record, so the page says so and offers to take it off.
//
// Before the first load lands (a new device, no snapshot) the store is empty,
// so the page would read "Level 1" and "No badges yet": it holds the shapes
// instead, and says so when that load failed, as You does (P6.18). Its way back names where it was opened from
// (You, or anywhere else: hooks/useYouBack).
import { useId, useRef } from 'react'
import { Link } from 'react-router-dom'
import {
  Button,
  ChoiceCard,
  ChoiceGroup,
  Empty,
  Icons,
  LevelCard,
  List,
  ListRow,
  Loading,
  MainColumn,
  PageColumns,
  PrivacyNote,
  ProgressBar,
  Rail,
  Section,
  Skeleton,
  SkeletonRow,
} from '../../ui'
import { Page } from '../../app/Screen.jsx'
import { useLeveling } from '../../hooks/useLeveling.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { supabase } from '../../services/supabase.js'
import { equipBadge, useTrackers } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { PRIVATE_XP_NOTE, XP_DAY_NOTE, XP_REACHED_NOTE, badgeGallery, levelCardProps, levelNote, reachedCut, xpDifferenceWords, xpRows, xpRowsTotal } from '../../utils/youSettings.js'
import { BadgeIcon } from '../you/BadgeIcon.jsx'
import LoadFailed from '../you/LoadFailed.jsx'
import s from './Achievements.module.css'

// The value no card has: a lost badge leaves None unchecked, so choosing
// None is a real change (a checked radio fires no change when clicked).
const LOST = '__lost__'

function Wear({ badges, wearing, lost }) {
  const noneRef = useRef(null)
  const noteId = useId()
  // The button goes with the note: focus lands on None, now chosen.
  const takeOff = () => {
    equipBadge('')
    pushToast(`Took off ${lost.name}.`)
    requestAnimationFrame(() => (noneRef.current || document.getElementById('main'))?.focus())
  }
  if (!badges.length && !lost) {
    return (
      <Empty icon={<Icons.star size={22} />} title="No badges yet">
        Log your first entry to earn one. The ones you earn can be worn beside your name.
      </Empty>
    )
  }
  return (
    <div className={s.tight}>
      {lost && (
        <div className={s.lost} role="status">
          <p className={s.lostText}>
            {`You still wear ${lost.name}, which you no longer hold. Take it off, or wear one you have.`}
          </p>
          <div>
            <Button variant="secondary" size="sm" onClick={takeOff}>
              {`Take off ${lost.name}`}
            </Button>
          </div>
        </div>
      )}
      {/* Wearing one writes the progress record, which anyone can read (spec 2.4): said before the choice. */}
      <PrivacyNote kind="public" id={noteId} className={s.note}>
        The badge you wear is public. It shows beside your name wherever your level does.
      </PrivacyNote>
      {badges.length > 0 && (
        <ChoiceGroup
          legend="Wear one beside your name"
          hideLegend
          value={wearing?.id || (lost ? LOST : '')}
          onChange={(id) => equipBadge(id)}
          aria-describedby={noteId}
        >
          <ChoiceCard ref={noneRef} value="" title="None" description="Just your name." />
          {badges.map((b) => (
            <ChoiceCard key={b.id} value={b.id} icon={<BadgeIcon id={b.id} size={24} />} title={b.name} description={b.how} />
          ))}
        </ChoiceGroup>
      )}
    </div>
  )
}

function ToEarn({ locked }) {
  if (!locked.length) return <p className={s.note}>You have every badge there is.</p>
  return (
    <List label="Badges still to earn">
      {locked.map((b, i) => (
        <ListRow
          key={b.id}
          title={b.name}
          subtitle={
            i === 0 && b.along ? (
              <>
                {b.how}
                <ProgressBar value={b.along.n} max={b.along.at} tone="ink" size="sm" className={s.bar} />
              </>
            ) : (
              b.how
            )
          }
          value={b.along?.words}
          leading={<BadgeIcon id={b.id} size={44} locked />}
          size="lg"
        />
      ))}
    </List>
  )
}

function Earned({ leveling }) {
  const rows = xpRows(leveling.sources)
  // The server's total, where it is over this device's count.
  const differs = leveling.source === 'appview' ? xpDifferenceWords(xpRowsTotal(rows), leveling.xp) : ''
  if (!rows.length) {
    return <p className={s.note}>Nothing yet. Logging, showing up each day and joining challenges all earn XP.</p>
  }
  return (
    <div className={s.tight}>
      <List label="XP by where it came from">
        {rows.map((r) => (
          <ListRow key={r.key} title={r.title} subtitle={r.detail} value={<strong>{r.xpText}</strong>} size="lg" />
        ))}
      </List>
      {rows.some((r) => r.key === 'day') && <p className={s.note}>{XP_DAY_NOTE}</p>}
      {reachedCut(leveling.sources) && <p className={s.note}>{XP_REACHED_NOTE}</p>}
      {leveling.privateXp > 0 && <p className={s.note}>{PRIVATE_XP_NOTE}</p>}
      <p className={s.note}>{differs || 'Streaks and boards earn badges, not XP.'}</p>
    </div>
  )
}

/**
 * The page's shapes while the account's first load is still on its way, or,
 * once it has failed (`failed`), what happened in their place.
 */
function Holding({ back, failed = false, again }) {
  if (failed) {
    return (
      <Page name="achievements" title="Achievements" back={back}>
        <LoadFailed key={again.attempt} again={again} />
      </Page>
    )
  }
  return (
    <Page name="achievements" title="Achievements" back={back}>
      <Loading label="Loading your level and badges">
        <div className={s.levelPanel}>
          <div className={s.levelSkeleton}>
            <Skeleton width="55%" height={26} />
            <Skeleton height={8} radius={4} />
            <Skeleton width="40%" height={13} />
          </div>
        </div>
        <div className={s.panelSkeleton}>
          <Skeleton width="45%" height={18} />
          <SkeletonRow />
          <SkeletonRow />
        </div>
      </Loading>
    </Page>
  )
}

export default function Achievements() {
  const back = useYouBack('you')
  const { status } = useTrackers()
  const leveling = useLeveling()
  // Here, not in the card, which goes when a Try again lands (focus: <main>).
  const again = useLoadRetry('level', status === 'error')
  if (status !== 'ready') return <Holding back={back} failed={status === 'error'} again={again} />
  const card = levelCardProps(leveling)
  const { earned, wear, locked, total, wearing, lost } = badgeGallery(leveling.earnedIds, leveling.equippedBadge, leveling.stats)

  return (
    <Page name="achievements" title="Achievements" back={back}>
      <PageColumns>
        <MainColumn>
          <div className={s.levelPanel}>
            <LevelCard
              level={card.level}
              title={card.title}
              xpToNext={card.xpToNext}
              nextLevel={card.nextLevel}
              progress={card.progress}
              label={card.label}
              note={levelNote(leveling)}
            />
            <List label="More about your level" className={s.levelLinks}>
              <ListRow
                title="Leaderboard"
                subtitle={supabase ? 'Everyone’s levels, ranked by XP' : 'Comes online soon'}
                href="/leaderboard"
                linkAs={Link}
                size="md"
              />
            </List>
          </div>
          <Section title="The badge you wear" meta={`${earned.length} of ${total} earned`} className={s.panel}>
            <Wear badges={wear} wearing={wearing} lost={lost} />
          </Section>
          <Section title="Still to earn" className={s.panel}>
            <ToEarn locked={locked} />
          </Section>
        </MainColumn>
        <Rail as="div">
          <Section title="How you earned XP" className={s.panel}>
            <Earned leveling={leveling} />
          </Section>
        </Rail>
      </PageColumns>
    </Page>
  )
}
