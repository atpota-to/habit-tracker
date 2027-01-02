// Invite friends (/settings/invites; plan P6.15, data-map §6.12, §3.6; not
// drawn: built from the settings pages' sections, D16's rows, Button,
// ProgressBar and PrivacyNote, as Private spaces is).
//
//   Invite friends   the primary opens the Invite sheet (D-73,
//                    screens/invite/InviteSheet.jsx), where what the invite is
//                    to is picked and it can be posted; Copy your link copies
//                    the plain one, to the app.
//   As a supporter   what bringing friends earns (utils/invites.js): what has
//                    been earned, the places on the way to the next step, the
//                    offer whole and who counts. Left out where the server
//                    offers nothing.
//   Joined through your link   the count (hooks/useReferralStats over
//                    referralService.readReferralCount: AppView), as a figure
//                    and a plain noun ("4 people"; the heading says the
//                    rest). Dark, it says counting comes online soon;
//                    configured but not yet seen answering, a 0 is hedged; a
//                    read that failed says so (an error: ink with the alert
//                    icon, in a polite region there from the start, so it is
//                    announced, and again when a second count fails) and
//                    offers to count again; offline, it says it needs a
//                    connection. Never a made-up figure. While it first
//                    counts, one line's shape: the common answer is a line.
//                    Count again keeps its button, busy, while it counts
//                    (the shape would take it, and focus, away); a count that
//                    lands without one takes focus to what it reads. Under it,
//                    each of them by name and whether they count toward the
//                    above yet.
//   Badges and XP    the ladder (utils/referrals.js#invitesModel): the next
//                    step and a bar toward it (how far you are is the bar's
//                    value, "4 of 10", for a screen reader: the figure above
//                    already prints the count), then one row per step (the
//                    badge and the rank it earns, Reached once it is, the
//                    highest reached marked as where you are), and the XP
//                    each person earns you. Only rewards that exist: the
//                    model leaves out referralService's premium colour
//                    schemes (the app has System, Light and Dark only) and its
//                    supporter perk, which went by who joined: the time as a
//                    supporter above goes by who uses the app.
//   One privacy sentence: who joined through your link is public.
// Opened from You or from Settings, its way back names which
// (hooks/useYouBack).
import { useEffect, useId, useRef, useState } from 'react'
import { AlertIcon, Avatar, Button, Card, Icons, List, ListRow, Loading, PrivacyNote, ProgressBar, Section, Skeleton, SubColumn } from '../../ui'
import { Link } from 'react-router-dom'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { profilePath } from '../../app/nav.js'
import { openInvite } from '../../app/overlays.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useInvites } from '../../hooks/useInvites.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useReferralStats } from '../../hooks/useReferralStats.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { seeAllLabel } from '../../utils/format.js'
import { earnedWords, friendStateWords, inviteCard, laterWords, ruleWords } from '../../utils/invites.js'
import { INVITES_PUBLIC, invitesModel } from '../../utils/referrals.js'
import { copyLink, inviteLink } from '../friends/share.js'
import InviteSlots from '../invite/InviteSlots.jsx'
import { BadgeIcon } from '../you/BadgeIcon.jsx'
import s from './Invites.module.css'

function YourLink({ session }) {
  return (
    <Section title="Your link" className={s.panel}>
      <p className={s.line}>It says you’re the one asking, to the app or to a challenge or a group of yours.</p>
      <div className={s.actions}>
        <Button size="sm" icon={<Icons.invite size={18} />} aria-haspopup="dialog" onClick={() => openInvite()}>
          Invite friends
        </Button>
        <Button variant="secondary" size="sm" onClick={() => copyLink(inviteLink(session), 'Invite link')}>
          Copy your link
        </Button>
      </div>
    </Section>
  )
}

/** What bringing friends earns (D-73): what you have, the way to the next step, and who counts. */
function AsSupporter({ invites, kept }) {
  const card = inviteCard(invites, { kept })
  const earned = earnedWords(invites)
  return (
    <Section title="Free months as a supporter" className={s.panel}>
      {earned && <p className={s.earned}>{earned}</p>}
      {card && (
        <Card tone="sunken" className={s.next}>
          <p className={s.nextWords}>{[card.line, laterWords(invites)].filter(Boolean).join(' ')}</p>
          <InviteSlots slots={card.slots} />
          {card.count && <p className="sr">{card.count}</p>}
        </Card>
      )}
      <p className={s.line}>{ruleWords(invites)}</p>
    </Section>
  )
}

const FRIENDS_SHOWN = 10
/** Who joined, by name, and whether they count yet: those who do first. */
function Friends({ invites }) {
  const order = ['counted', 'started', 'before']
  const friends = [...(invites?.friends || [])].sort((x, y) => order.indexOf(x.state) - order.indexOf(y.state))
  const people = useProfiles(friends.map((f) => f.did))
  const [all, setAll] = useState(false)
  if (!friends.length) return null
  const rows = all ? friends : friends.slice(0, FRIENDS_SHOWN)
  const who = new Map(people.map((p) => [p.did, p]))
  return (
    <>
      <List label="Who joined" className={s.steps}>
        {rows.map(({ did, state }) => {
          const p = who.get(did)
          const name = p?.displayName || (p?.handle ? `@${p.handle}` : 'Someone new')
          return (
            <ListRow
              key={did}
              title={name}
              subtitle={friendStateWords(state, invites)}
              leading={<Avatar name={p?.displayName || p?.handle || ''} src={p?.avatar || undefined} size={40} />}
              trailing={state === 'counted' ? <Icons.check size={18} /> : undefined}
              href={profilePath(did)}
              linkAs={Link}
            />
          )
        })}
      </List>
      {friends.length > rows.length && (
        <div className={s.actions}>
          <Button variant="secondary" size="sm" onClick={() => setAll(true)}>
            {seeAllLabel(friends.length)}
          </Button>
        </div>
      )}
    </>
  )
}

/**
 * Count again: `busy` from the press until that read comes back
 * (`stats.settled` moves); then, if its button went with the answer, focus
 * goes to `reading` (the figure, or the line said in its place).
 */
function useCountAgain(stats) {
  const [at, setAt] = useState(null)
  const busy = at != null && at === stats.settled && stats.online
  const reading = useRef(null)
  const was = useRef(false)
  useEffect(() => {
    if (busy) {
      was.current = true
      return
    }
    if (!was.current) return
    was.current = false
    const el = document.activeElement
    if (!el || el === document.body) reading.current?.focus({ preventScroll: true })
  }, [busy])
  const press = () => {
    setAt(stats.settled)
    stats.refresh()
  }
  return { busy, press, reading }
}

function Joined({ m, stats, again, invites }) {
  const { reading } = m
  const failed = stats.failed && stats.online && (!stats.loading || again.busy)
  let body = null
  let countAgain = false
  if (stats.loading && !again.busy && stats.state !== 'dark') {
    body = (
      <Loading label="Counting who joined through your link">
        <div className={s.lineSkeleton}>
          <Skeleton width="60%" height={14} />
        </div>
      </Loading>
    )
  } else if (failed) {
    countAgain = true
  } else if (reading.figure) {
    body = (
      <>
        <p ref={again.reading} tabIndex={-1} className={s.reading}>
          <span className={s.figure}>{reading.figure}</span> <span className={s.noun}>{reading.noun}</span>
        </p>
        <p className={s.line}>{`${m.xp.toLocaleString()} XP toward your level so far.`}</p>
      </>
    )
  } else {
    body = (
      <p ref={again.reading} tabIndex={-1} className={s.line}>
        {reading.line}
      </p>
    )
    countAgain = stats.state === 'unknown' && stats.online
  }
  return (
    <Section title="Joined through your link" className={s.panel}>
      <div role="status">
        {/* Keyed by the reads that came back, so a second failure is said again. */}
        {failed && (
          <p key={stats.settled} className={s.failed}>
            <AlertIcon />
            <span>{reading.line}</span>
          </p>
        )}
      </div>
      {body}
      {/* One Count again in one place, so a failed count that comes back
          hedged (a 0 the AppView hasn't proved) keeps the same button, and
          focus on it. */}
      {countAgain && (
        <div className={s.actions}>
          <Button variant="secondary" size="sm" busy={again.busy} busyLabel="Counting" onClick={again.press}>
            Count again
          </Button>
        </div>
      )}
      <Friends invites={invites} />
    </Section>
  )
}

/** A step that earns a rank alone (Champion): the badge's circle with a trophy. */
function RankMark({ reached }) {
  return (
    <span className={s.rankMark} data-reached={reached || undefined} aria-hidden="true">
      <Icons.trophy size={17} />
    </span>
  )
}

function Ladder({ m }) {
  return (
    <Section title="Badges and XP" className={s.panel}>
      {m.next && (
        <Card tone="sunken" className={s.next}>
          {/* The bar is named by these words, so they are said once, by it. */}
          <p className={s.nextWords} aria-hidden="true">
            {m.next.words}
          </p>
          <ProgressBar value={m.progress.value} max={m.progress.max} tone="ink" label={m.next.words} valueText={m.progress.words} />
        </Card>
      )}
      <List label="What invites earn" className={s.steps}>
        {m.steps.map((st) => (
          <ListRow
            key={st.at}
            size="lg"
            current={st.current ? 'step' : false}
            leading={st.badge ? <BadgeIcon id={st.badge.id} locked={!st.reached} /> : <RankMark reached={st.reached} />}
            title={<span className={s.stepTitle}>{st.people}</span>}
            subtitle={st.words}
            value={st.reached ? 'Reached' : undefined}
            chevron={false}
          />
        ))}
      </List>
      <p className={s.line}>{m.xpWords}</p>
    </Section>
  )
}

export default function Invites() {
  const back = useYouBack('settings')
  const titleId = useId()
  const { session } = useAuth()
  const stats = useReferralStats()
  const again = useCountAgain(stats)
  // A Count again keeps saying what the last count did until its own lands.
  const m = invitesModel({ count: stats.count, state: stats.state, online: stats.online, loading: stats.loading && !again.busy, failed: stats.failed })
  const { invites, kept } = useInvites()
  return (
    <Screen name="invites" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Invite friends" back={back} titleId={titleId} />
        <ScreenBody>
          <div className={s.sections}>
            <YourLink session={session} />
            {invites && <AsSupporter invites={invites} kept={kept} />}
            <Joined m={m} stats={stats} again={again} invites={invites} />
            <Ladder m={m} />
            <PrivacyNote kind="public" className={s.note}>
              {INVITES_PUBLIC}
            </PrivacyNote>
          </div>
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
